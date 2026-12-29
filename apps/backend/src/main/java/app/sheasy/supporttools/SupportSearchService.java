package app.sheasy.supporttools;

import app.sheasy.auth.AccountDeletionService;
import app.sheasy.auth.api.NormalizedEmail;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.PiiMasker;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/**
 * SUP-T1 {@code find} (specs/support-tools.md §3.1): read only, masked output, one audit row per search. The search
 * value is never logged or stored.
 */
@Service
public class SupportSearchService {

    static final int MAX_RESULTS = 10;
    private static final Duration MAX_WINDOW = Duration.ofHours(48);
    private static final Duration FUTURE_SKEW = Duration.ofMinutes(5);
    private static final Pattern SLUG = Pattern.compile("^[a-z0-9-]{3,30}$");
    private static final Pattern PHONE = Pattern.compile("^\\+994[0-9]{9}$");
    private static final Pattern FIRST_CHAR = Pattern.compile("^[a-z0-9]$");
    private static final Pattern DOMAIN = Pattern.compile("^[a-z0-9-]+(\\.[a-z0-9-]+)+$");

    private final JdbcTemplate jdbc;
    private final PiiHasher hasher;
    private final SupportActionLog actions;
    private final Clock clock;

    public SupportSearchService(JdbcTemplate jdbc, PiiHasher hasher, SupportActionLog actions, Clock clock) {
        this.jdbc = jdbc;
        this.hasher = hasher;
        this.actions = actions;
        this.clock = clock;
    }

    public Result search(SupportCall call, FindAccountController.SearchRequest request) {
        rejectFieldsOfOtherModes(request);
        Found found = switch (request.mode()) {
            case email -> byEmail(request.email());
            case slug -> bySlug(request.slug());
            case phone -> byPhone(request.phone());
            case masked -> byMasked(request);
        };
        boolean truncated = found.accounts().size() > MAX_RESULTS;
        List<Account> accounts = truncated ? found.accounts().subList(0, MAX_RESULTS) : found.accounts();
        actions.record(call, "find_" + request.mode(), accounts.size() == 1 ? accounts.get(0).userId() : null, "ok");
        return new Result(accounts, found.accountDeleted(), truncated);
    }

    private Found byEmail(String input) {
        require("email", input);
        String email = input.trim().toLowerCase(Locale.ROOT);
        if (email.length() > 254 || !NormalizedEmail.PATTERN.matcher(email).matches()) {
            throw invalid("email", "invalid");
        }
        // An account matching both ways (the address was returned) is listed once, as current_email.
        return new Found(accounts(null, """
                SELECT id AS user_id, 'current_email' AS matched_by, CAST(NULL AS timestamptz) AS changed_at
                  FROM users WHERE email = ?
                UNION ALL
                SELECT l.user_id, 'previous_email', max(l.changed_at) FROM email_change_log l
                  JOIN users c ON c.id = l.user_id
                 WHERE l.old_email_hash = ? AND c.email <> ? GROUP BY l.user_id
                """, email, hasher.hashEmail(email), email), false);
    }

    private Found bySlug(String input) {
        require("slug", input);
        String slug = input.trim().toLowerCase(Locale.ROOT);
        if (!SLUG.matcher(slug).matches()) {
            throw invalid("slug", "invalid");
        }
        List<UUID> owners = jdbc.query("SELECT business_id FROM business_slugs WHERE slug = ?",
                (rs, row) -> rs.getObject("business_id", UUID.class), slug);
        if (owners.isEmpty()) {
            return new Found(List.of(), false);
        }
        if (owners.get(0) == null) {
            return new Found(List.of(), true);
        }
        return new Found(accounts(slug, """
                SELECT user_id, 'slug' AS matched_by, CAST(NULL AS timestamptz) AS changed_at
                  FROM business_members WHERE business_id = ? AND role = 'owner'
                """, owners.get(0)), false);
    }

    private Found byPhone(String phone) {
        require("phone", phone);
        if (!PHONE.matcher(phone).matches()) {
            throw invalid("phone", "invalid");
        }
        return new Found(accounts(null, """
                SELECT m.user_id, 'phone' AS matched_by, CAST(NULL AS timestamptz) AS changed_at
                  FROM businesses p JOIN business_members m ON m.business_id = p.id AND m.role = 'owner'
                 WHERE p.contact_phone = ?
                """, phone), false);
    }

    private Found byMasked(FindAccountController.SearchRequest request) {
        require("firstChar", request.firstChar());
        require("domain", request.domain());
        require("changedFrom", request.changedFrom());
        require("changedTo", request.changedTo());
        if (!FIRST_CHAR.matcher(request.firstChar()).matches()) {
            throw invalid("firstChar", "invalid");
        }
        String domain = request.domain().toLowerCase(Locale.ROOT);
        if (domain.length() > 253 || !DOMAIN.matcher(domain).matches()) {
            throw invalid("domain", "invalid");
        }
        Instant from = request.changedFrom().toInstant();
        Instant to = request.changedTo().toInstant();
        if (!from.isBefore(to) || Duration.between(from, to).compareTo(MAX_WINDOW) > 0
                || to.isAfter(clock.instant().plus(FUTURE_SKEW))) {
            throw invalid("changedTo", "invalid");
        }
        // No LIKE: the input can never act as a wildcard.
        return new Found(accounts(null, """
                SELECT c.id AS user_id, 'masked_email' AS matched_by, max(l.changed_at) AS changed_at
                  FROM users c JOIN email_change_log l ON l.user_id = c.id
                 WHERE left(c.email, 1) = ? AND split_part(c.email, '@', 2) = ? AND l.changed_at BETWEEN ? AND ?
                 GROUP BY c.id
                """, request.firstChar(), domain, Timestamp.from(from), Timestamp.from(to)), false);
    }

    /** {@code matches}: constant SQL returning {@code (user_id, matched_by, changed_at)}; values only as parameters. */
    private List<Account> accounts(String searchedSlug, String matches, Object... args) {
        return jdbc.query("SELECT u.id, u.email, u.email_is_private_relay, u.created_at, u.last_login_at, "
                + "b.id AS business_id, b.slug, b.booking_enabled, b.contact_phone, x.matched_by, x.changed_at, "
                + "(SELECT max(changed_at) FROM email_change_log WHERE user_id = u.id) AS last_change, "
                + "ARRAY(SELECT DISTINCT provider FROM auth_identities WHERE user_id = u.id ORDER BY provider) AS providers "
                + "FROM (" + matches + ") x JOIN users u ON u.id = x.user_id "
                + "LEFT JOIN business_members bm ON bm.user_id = u.id AND bm.role = 'owner' "
                + "LEFT JOIN businesses b ON b.id = bm.business_id "
                + "ORDER BY u.created_at, u.id LIMIT " + (MAX_RESULTS + 1),
                (rs, row) -> account(rs, searchedSlug), args);
    }

    private Account account(ResultSet rs, String searchedSlug) throws SQLException {
        String slug = rs.getString("slug");
        Instant lastChange = instant(rs, "last_change");
        Instant lockedUntil = lastChange == null ? null : lastChange.plus(AccountDeletionService.EMAIL_CHANGE_LOCK);
        return new Account(rs.getObject("id", UUID.class), PiiMasker.maskEmail(rs.getString("email")),
                rs.getBoolean("email_is_private_relay"), instant(rs, "created_at"), instant(rs, "last_login_at"),
                rs.getObject("business_id", UUID.class), slug,
                slug == null ? null : searchedSlug == null || searchedSlug.equals(slug),
                rs.getObject("booking_enabled", Boolean.class), PiiMasker.maskPhone(rs.getString("contact_phone")),
                lastChange, lockedUntil != null && lockedUntil.isAfter(clock.instant()) ? lockedUntil : null,
                List.of((String[]) rs.getArray("providers").getArray()), rs.getString("matched_by"),
                instant(rs, "changed_at"));
    }

    private static Instant instant(ResultSet rs, String column) throws SQLException {
        Timestamp value = rs.getTimestamp(column);
        return value == null ? null : value.toInstant();
    }

    private static void rejectFieldsOfOtherModes(FindAccountController.SearchRequest request) {
        Map<String, Object> fields = new LinkedHashMap<>();
        fields.put("email", request.email());
        fields.put("slug", request.slug());
        fields.put("phone", request.phone());
        fields.put("firstChar", request.firstChar());
        fields.put("domain", request.domain());
        fields.put("changedFrom", request.changedFrom());
        fields.put("changedTo", request.changedTo());
        List<String> own = switch (request.mode()) {
            case email -> List.of("email");
            case slug -> List.of("slug");
            case phone -> List.of("phone");
            case masked -> List.of("firstChar", "domain", "changedFrom", "changedTo");
        };
        List<String> foreign = new ArrayList<>();
        fields.forEach((name, value) -> {
            if (value != null && !own.contains(name)) {
                foreign.add(name);
            }
        });
        if (!foreign.isEmpty()) {
            throw invalid(foreign.get(0), "not_allowed");
        }
    }

    private static void require(String field, Object value) {
        if (value == null) {
            throw invalid(field, "required");
        }
    }

    private static ApiException invalid(String field, String code) {
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid",
                Map.of("fields", List.of(Map.of("field", field, "code", code))));
    }

    private record Found(List<Account> accounts, boolean accountDeleted) {
    }

    public record Result(List<Account> results, boolean accountDeleted, boolean truncated) {
    }

    /** Nulls are written, as in the response example of §3.1. */
    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record Account(UUID userId, String emailMasked, boolean emailIsPrivateRelay, Instant createdAt,
                          Instant lastLoginAt, UUID businessId, String slug, Boolean slugIsCurrent, Boolean bookingEnabled,
                          String contactPhoneMasked, Instant lastEmailChangeAt, Instant deletionLockedUntil,
                          List<String> linkedProviders, String matchedBy, Instant emailChangedAt) {
    }
}
