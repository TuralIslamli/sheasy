package app.sheasy.auth;

import app.sheasy.event.DomainEventPublisher;
import app.sheasy.profile.SlugService;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Creates user + business + owner membership + random slug + events in one transaction (AUTH-01 rule 12, release-1
 * §6.18 rule 2). Reused by AUTH-02. All timestamps, including {@code tokens_valid_after}, come from the application
 * {@link Clock} (Leyla PROFILE-06 F-7). A parallel sign-up with the same email ends in
 * {@link org.springframework.dao.DuplicateKeyException} on {@code users_email_uq}; callers re-read the user
 * ({@link AccountService#createOrSignIn}).
 */
@Service
public class AccountCreationService {

    static final String PRIVATE_RELAY_DOMAIN = "@privaterelay.appleid.com";

    private final JdbcTemplate jdbc;
    private final DomainEventPublisher events;
    private final SlugService slugs;
    private final Clock clock;

    public AccountCreationService(JdbcTemplate jdbc, DomainEventPublisher events, SlugService slugs, Clock clock) {
        this.jdbc = jdbc;
        this.events = events;
        this.slugs = slugs;
        this.clock = clock;
    }

    /** @return the new user id */
    @Transactional
    public UUID create(NewAccount account) {
        OffsetDateTime now = OffsetDateTime.ofInstant(clock.instant(), ZoneOffset.UTC);
        UUID userId = UUID.randomUUID();
        jdbc.update("INSERT INTO users (id, email, email_verified_at, email_is_private_relay, locale, status, "
                        + "tokens_valid_after, last_login_at, terms_accepted_at, terms_version, privacy_policy_version, "
                        + "created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'active', ?, ?, ?, ?, ?, ?, ?)",
                userId, account.email(), now, account.email().endsWith(PRIVATE_RELAY_DOMAIN), account.locale().name(),
                now, now, now, account.termsVersion(), account.privacyPolicyVersion(), now, now);

        UUID businessId = UUID.randomUUID();
        String slug = slugs.reserveRandom();
        jdbc.update("INSERT INTO businesses (id, display_name, contact_phone, sectors, slug, timezone, booking_enabled, "
                        + "buffer_minutes, subscription_tier, created_at, updated_at) "
                        + "VALUES (?, NULL, NULL, '{}', ?, 'Asia/Baku', true, 0, 'free', ?, ?)",
                businessId, slug, now, now);
        jdbc.update("UPDATE business_slugs SET business_id = ? WHERE slug = ?", businessId, slug);
        jdbc.update("INSERT INTO business_members (business_id, user_id, role, created_at, updated_at) "
                + "VALUES (?, ?, 'owner', ?, ?)", businessId, userId, now, now);

        events.publish(businessId, userId, "account.created", null, Map.of("method", account.method()));
        events.publish(businessId, userId, "user.signed_in", null, Map.of("method", account.method(), "isNewUser", true));
        return userId;
    }
}
