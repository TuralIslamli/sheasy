package app.sheasy.auth;

import app.sheasy.event.DomainEventPublisher;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/** Resolves the user of a verified email: sign-in of an existing user or account creation (AUTH-01 rules 11–13). */
@Service
public class AccountService {

    private final JdbcTemplate jdbc;
    private final DomainEventPublisher events;
    private final AccountCreationService creation;
    private final TransactionTemplate tx;
    private final Clock clock;
    private final ObjectProvider<AccountCreationHook> hooks;

    public AccountService(JdbcTemplate jdbc, DomainEventPublisher events, AccountCreationService creation,
                          TransactionTemplate tx, Clock clock, ObjectProvider<AccountCreationHook> hooks) {
        this.jdbc = jdbc;
        this.events = events;
        this.creation = creation;
        this.tx = tx;
        this.clock = clock;
        this.hooks = hooks;
    }

    /**
     * Existing user with {@code users.email = email}: {@code last_login_at = now} and {@code user.signed_in
     * {method, isNewUser: false}} in one transaction. Empty when there is no such user.
     */
    public Optional<UUID> signInExisting(String email, String method) {
        return tx.execute(status -> {
            List<UUID> ids = jdbc.query("SELECT id FROM users WHERE email = ? FOR UPDATE",
                    (rs, row) -> rs.getObject("id", UUID.class), email);
            if (ids.isEmpty()) {
                return Optional.<UUID>empty();
            }
            UUID userId = ids.get(0);
            OffsetDateTime now = OffsetDateTime.ofInstant(clock.instant(), ZoneOffset.UTC);
            jdbc.update("UPDATE users SET last_login_at = ?, updated_at = ? WHERE id = ?", now, now, userId);
            events.publish(businessOf(userId), userId, "user.signed_in", null, Map.of("method", method, "isNewUser", false));
            return Optional.of(userId);
        });
    }

    /**
     * Creates the account; if a parallel sign-up created the same email first, signs that user in instead.
     */
    public SignInResult createOrSignIn(NewAccount account) {
        hooks.ifAvailable(hook -> hook.beforeCreate(account.email()));
        try {
            return new SignInResult(creation.create(account), true);
        } catch (DuplicateKeyException e) {
            return signInExisting(account.email(), account.method()).map(userId -> new SignInResult(userId, false))
                    .orElseThrow(() -> e);
        }
    }

    /** R1 invariant: exactly one membership (release-1 §6.18 rule 3); anything else is a data error (500). */
    private UUID businessOf(UUID userId) {
        List<UUID> businesses = jdbc.query("SELECT business_id FROM business_members WHERE user_id = ?",
                (rs, row) -> rs.getObject("business_id", UUID.class), userId);
        if (businesses.size() != 1) {
            throw new IllegalStateException("User does not have exactly one business membership");
        }
        return businesses.get(0);
    }

    public record SignInResult(UUID userId, boolean isNewUser) {
    }
}
