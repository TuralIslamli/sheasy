package app.sheasy.profile;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.ratelimit.RateLimiter;
import app.sheasy.common.text.TextFold;
import app.sheasy.event.DomainEventPublisher;
import java.security.SecureRandom;
import java.sql.Timestamp;
import java.text.Normalizer;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Public slug (PROFILE-02): random slug at sign-up, regeneration from the name, manual change, availability and
 * resolution of current and historical slugs. Uniqueness is the primary key of {@code business_slugs} (all slugs ever
 * used, including those of deleted accounts with {@code business_id IS NULL}): a slug row is inserted with
 * {@code ON CONFLICT DO NOTHING}, so of two parallel requests for the same slug exactly one wins. Changes run under the
 * per-business lock (rule 9). {@code displayName} is PII: never logged.
 */
@Service
public class SlugService implements SlugAutoRegeneration {

    static final Pattern FORMAT = Pattern.compile("^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$");
    /** Leyla F-1, D-78: forbidden inside a word or as adjacent whole words, also with look-alike digits. */
    static final List<String> BRAND_TOKENS = List.of("sheasy", "birbank", "kapitalbank", "birpay");
    /** Leyla F-3: a reserved list without these words is a configuration error. */
    static final List<String> REQUIRED_RESERVED = List.of("sheasy", "birbank", "kapitalbank", "birpay", "admin", "api", "support");
    private static final String ALPHABET = "abcdefghijklmnopqrstuvwxyz0123456789";
    private static final int RANDOM_ATTEMPTS = 5;
    private static final int MAX_LENGTH = 30;
    private static final int MANUAL_CHANGES = 3;
    private static final Duration MANUAL_WINDOW = Duration.ofDays(30);
    private static final int CHECKS_PER_MINUTE = 30;

    public enum Unavailable { invalid, reserved, taken }

    private final JdbcTemplate jdbc;
    private final DomainEventPublisher events;
    private final RateLimiter rateLimiter;
    private final Clock clock;
    private final Set<String> reserved;
    private final List<String> reservedPrefixes;
    private final SecureRandom random = new SecureRandom();

    SlugService(JdbcTemplate jdbc, DomainEventPublisher events, RateLimiter rateLimiter, Clock clock,
                @Value("${sheasy.slug.reserved}") Set<String> reserved,
                @Value("${sheasy.slug.reserved-prefixes}") List<String> reservedPrefixes) {
        this.jdbc = jdbc;
        this.events = events;
        this.rateLimiter = rateLimiter;
        this.clock = clock;
        this.reserved = lowerCased(reserved);
        this.reservedPrefixes = List.copyOf(lowerCased(reservedPrefixes));
        if (this.reservedPrefixes.isEmpty() || !this.reserved.containsAll(REQUIRED_RESERVED)) {
            throw new IllegalStateException("sheasy.slug.reserved must contain " + REQUIRED_RESERVED
                    + " and sheasy.slug.reserved-prefixes must not be empty");
        }
    }

    private static Set<String> lowerCased(java.util.Collection<String> values) {
        Set<String> result = new java.util.LinkedHashSet<>();
        for (String value : values) {
            String entry = value.strip().toLowerCase(Locale.ROOT);
            if (!entry.isEmpty()) {
                result.add(entry);
            }
        }
        return Set.copyOf(result);
    }

    /**
     * Rule 4: reserves {@code usta-} + 6 SecureRandom {@code [a-z0-9]} for {@code businessId} ({@code source='random'}),
     * skipping a reserved one (rule 2).
     * The caller inserts the business with this slug in the same transaction ({@code business_slugs_business_fk} is
     * deferred), so the slug row never exists without its owner (Leyla F-4).
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public String reserveRandom(UUID businessId) {
        for (int attempt = 0; attempt < RANDOM_ATTEMPTS; attempt++) {
            StringBuilder slug = new StringBuilder("usta-");
            for (int i = 0; i < 6; i++) {
                slug.append(ALPHABET.charAt(random.nextInt(ALPHABET.length())));
            }
            // TECH-14: brand tokens too, e.g. usta-sheasy (~1 in 2 billion).
            if (!isReserved(slug.toString()) && insert(slug.toString(), businessId, "random")) {
                return slug.toString();
            }
        }
        throw new IllegalStateException("No free random slug");
    }

    /**
     * Rule 5. Runs inside the profile update, which already holds the business lock. Invalid base (e.g. {@code ee}) →
     * the slug stays; reserved or taken → {@code base-2} … {@code base-99}; none free → the slug stays. No event.
     */
    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void regenerateFromName(UUID businessId, String displayName) {
        // «Still random» = source of the current slug (Leyla F-7), not the usta-xxxxxx pattern.
        Boolean stillRandom = jdbc.queryForObject("SELECT NOT b.slug_customized AND s.source = 'random' FROM businesses b "
                + "JOIN business_slugs s ON s.slug = b.slug WHERE b.id = ? FOR UPDATE OF b", Boolean.class, businessId);
        if (!Boolean.TRUE.equals(stillRandom)) {
            return;
        }
        String base = cut(TextFold.fold(displayName).replaceAll("[^a-z0-9]+", "-").replaceAll("^-+", ""), MAX_LENGTH);
        if (!FORMAT.matcher(base).matches()) {
            return;
        }
        for (int n = 1; n <= 99; n++) {
            String suffix = n == 1 ? "" : "-" + n;
            String candidate = cut(base, MAX_LENGTH - suffix.length()) + suffix;
            if (FORMAT.matcher(candidate).matches() && !isReserved(candidate) && insert(candidate, businessId, "name")) {
                jdbc.update("UPDATE businesses SET slug = ?, updated_at = ? WHERE id = ?", candidate, now(), businessId);
                return;
            }
        }
    }

    /** Rules 1–3, 6, 9: manual change under the business lock; one {@code slug.changed} per counted change. */
    @Transactional
    public void change(UUID userId, UUID businessId, String requested) {
        String slug = normalize(requested);
        String current = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ? FOR UPDATE", String.class, businessId);
        if (slug.equals(current)) {
            return;
        }
        if (!FORMAT.matcher(slug).matches()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SLUG_INVALID, "Slug format is invalid");
        }
        if (isReserved(slug)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.SLUG_RESERVED, "Slug is reserved");
        }
        enforceChangeLimit(businessId);
        if (!insert(slug, businessId, "manual") && !businessId.equals(owner(slug))) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SLUG_TAKEN, "Slug is taken");
        }
        jdbc.update("UPDATE businesses SET slug = ?, slug_customized = true, updated_at = ? WHERE id = ?", slug, now(), businessId);
        events.publish(businessId, userId, "slug.changed", null, Map.of());
    }

    /**
     * Rule 7: {@code null} when the caller may take {@code normalized} (free, the caller's current slug or one of the
     * caller's historical slugs), else the reason. 30 checks per minute per user.
     */
    @Transactional(readOnly = true)
    public Unavailable check(UUID userId, UUID businessId, String normalized) {
        rateLimiter.enforce("slugchk:" + userId, CHECKS_PER_MINUTE, Duration.ofMinutes(1));
        if (!FORMAT.matcher(normalized).matches()) {
            return Unavailable.invalid;
        }
        if (isReserved(normalized)) {
            return Unavailable.reserved;
        }
        List<UUID> owners = jdbc.query("SELECT business_id FROM business_slugs WHERE slug = ?",
                (rs, row) -> rs.getObject("business_id", UUID.class), normalized);
        return owners.isEmpty() || businessId.equals(owners.get(0)) ? null : Unavailable.taken;
    }

    /**
     * Rule 8 (used by the public endpoints of BOOKING-01): current or historical slug → business. Unknown slug or a slug
     * of a deleted account ({@code business_id IS NULL}) or of a business blocked by support ({@code blocked_at}, SUP-T5)
     * → {@code 404 MASTER_NOT_FOUND}, the same answer for all three.
     */
    @Transactional(readOnly = true)
    public UUID resolve(String slug) {
        List<UUID> owners = slug == null ? List.of() : jdbc.query("SELECT CASE WHEN b.blocked_at IS NULL THEN s.business_id END "
                        + "AS business_id FROM business_slugs s LEFT JOIN businesses b ON b.id = s.business_id WHERE s.slug = ?",
                (rs, row) -> rs.getObject("business_id", UUID.class), slug.toLowerCase(Locale.ROOT));
        if (owners.isEmpty() || owners.get(0) == null) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.MASTER_NOT_FOUND, "Master not found");
        }
        return owners.get(0);
    }

    boolean isReserved(String slug) {
        if (reserved.contains(slug) || reservedPrefixes.stream().anyMatch(slug::startsWith)) {
            return true;
        }
        return containsBrandToken(slug);
    }

    /**
     * D-78, D-79 for any text: the slug, and the master's {@code displayName} (TECH-17). The text is folded
     * ({@link TextFold}) and split into words at every run of characters other than {@code [a-z0-9]}; for a slug that is
     * exactly the split at {@code -}.
     */
    public static boolean containsBrandToken(String text) {
        // TECH-06 (Leyla): Cyrillic is read both ways, so "Шеасы" (transliterated) and "Sheаsу" (look-alikes) are caught.
        // Greek is not transliterated by TextFold, so its look-alikes apply in both readings ("ΒΙРbank" mixes the two).
        return foldedHasBrandToken(latinLookAlikes(text, false)) || foldedHasBrandToken(latinLookAlikes(text, true));
    }

    /**
     * Brand check only (TextFold stays a transliteration): Cyrillic and Greek letters that look like Latin ones. Greek ν and
     * υ read as {@code y}: no brand token has {@code v} or {@code u}, and Sheasν / Sheasυ must be caught. Cyrillic Ӏ/ӏ
     * (palochka) becomes {@code 1}, which the skeleton tries both as {@code i} and as {@code l}.
     * shortcut: Latin small capitals (ꜱʜᴇᴀꜱʏ) and other scripts are not mapped, add them if one is seen in a real name.
     */
    private static final String LOOK_ALIKE_FROM =
            "аеорсухіѕһјкмнтвАЕОРСУХІЅҺЈКМНТВӀӏαεορνυκιΑΕΟΡΝΥΚΒΗΙΤΖΜΧ";
    private static final String LOOK_ALIKE_TO =
            "aeopcyxishjkmhtbAEOPCYXISHJKMHTB11aeopyykiAEOPNYKBHITZMX";

    private static String latinLookAlikes(String text, boolean cyrillic) {
        StringBuilder latin = new StringBuilder(text.length());
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            int at = cyrillic || Character.UnicodeBlock.of(c) != Character.UnicodeBlock.CYRILLIC ? LOOK_ALIKE_FROM.indexOf(c) : -1;
            latin.append(at >= 0 ? LOOK_ALIKE_TO.charAt(at) : c);
        }
        return latin.toString();
    }

    private static boolean foldedHasBrandToken(String text) {
        // Skeleton (Leyla F-1): look-alike digits as letters; 1 is tried both as i and as l.
        // F-2: fold first (ş, ə…), then NFKD without marks (é → e, fullwidth Ｓ → s).
        String plain = Normalizer.normalize(TextFold.fold(text), Normalizer.Form.NFKD).replaceAll("\\p{M}+", "")
                .toLowerCase(Locale.ROOT);
        String skeleton = plain.replace('0', 'o').replace('3', 'e').replace('4', 'a').replace('5', 's')
                .replaceAll("^[^a-z0-9]+", "");
        return hasBrandToken(skeleton.replace('1', 'i').split("[^a-z0-9]+"))
                || hasBrandToken(skeleton.replace('1', 'l').split("[^a-z0-9]+"));
    }

    /**
     * D-78, D-79: a token inside one word, or two or more adjacent whole words that together are exactly the token or the
     * token with one extra letter at the start or the end.
     */
    private static boolean hasBrandToken(String[] words) {
        for (int from = 0; from < words.length; from++) {
            if (BRAND_TOKENS.stream().anyMatch(words[from]::contains)) {
                return true;
            }
            StringBuilder run = new StringBuilder(words[from]);
            for (int to = from + 1; to < words.length; to++) {
                String joined = run.append(words[to]).toString();
                if (BRAND_TOKENS.stream().anyMatch(t -> joined.equals(t) || joined.length() == t.length() + 1
                        && (joined.startsWith(t) || joined.endsWith(t)))) {
                    return true;
                }
            }
        }
        return false;
    }

    /**
     * Rule 6: counted from {@code slug.changed} events, not from {@code business_slugs} rows, because switching back to
     * an own historical slug inserts no row but is a change. {@code Retry-After} = until the oldest of the 3 leaves the window.
     */
    private void enforceChangeLimit(UUID businessId) {
        Instant now = clock.instant();
        List<Instant> recent = jdbc.query("SELECT occurred_at FROM domain_events WHERE business_id = ? "
                        + "AND event_type = 'slug.changed' AND occurred_at > ? ORDER BY occurred_at DESC LIMIT ?",
                (rs, row) -> rs.getObject("occurred_at", OffsetDateTime.class).toInstant(),
                businessId, Timestamp.from(now.minus(MANUAL_WINDOW)), MANUAL_CHANGES);
        if (recent.size() >= MANUAL_CHANGES) {
            Duration wait = Duration.between(now, recent.get(MANUAL_CHANGES - 1).plus(MANUAL_WINDOW));
            throw new RateLimitExceededException(ErrorCode.SLUG_CHANGE_LIMIT, (wait.toMillis() + 999) / 1000);
        }
    }

    private boolean insert(String slug, UUID businessId, String source) {
        return jdbc.update("INSERT INTO business_slugs (slug, business_id, source, created_at) VALUES (?, ?, ?, ?) "
                + "ON CONFLICT (slug) DO NOTHING", slug, businessId, source, now()) == 1;
    }

    private UUID owner(String slug) {
        return jdbc.queryForObject("SELECT business_id FROM business_slugs WHERE slug = ?", UUID.class, slug);
    }

    private Timestamp now() {
        return Timestamp.from(clock.instant());
    }

    /** First {@code max} characters, trailing {@code -} removed. */
    private static String cut(String text, int max) {
        String cut = text.length() > max ? text.substring(0, max) : text;
        return cut.replaceAll("-+$", "");
    }

    /** Rules 1 and 7: only lower-cased; no trimming. */
    public static String normalize(String raw) {
        return Objects.requireNonNull(raw).toLowerCase(Locale.ROOT);
    }
}
