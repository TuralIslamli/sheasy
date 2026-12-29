package app.sheasy.supporttools;

import app.sheasy.auth.SessionService;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.user.UserRepository;
import java.time.Instant;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * SUP-T2 {@code revoke-sessions} (specs/support-tools.md §3.2): the same effect as «log out on all devices» (AUTH-04)
 * without the master's limit {@code logoutall:user:*}. Database half and audit row in one transaction, Redis after
 * commit with retries; a Redis failure is reported, not thrown ({@code tokens_valid_after} already rejects every token).
 */
@Service
public class SupportSessionService {

    private static final Logger log = LoggerFactory.getLogger(SupportSessionService.class);
    static final String ACTION = "revoke_sessions";
    /** Pauses before the 2nd, 3rd and 4th Redis attempt, as {@code LogoutAllService}. */
    static final long[] RETRY_DELAYS_MILLIS = {100, 500, 2000};

    private final SessionService sessions;
    private final SupportActionLog actions;
    private final UserRepository users;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate transactions;

    public SupportSessionService(SessionService sessions, SupportActionLog actions, UserRepository users,
                                 JdbcTemplate jdbc, TransactionTemplate transactions) {
        this.sessions = sessions;
        this.actions = actions;
        this.users = users;
        this.jdbc = jdbc;
        this.transactions = transactions;
    }

    public Preview preview(SupportCall call, UUID userId) {
        if (!users.existsById(userId)) {
            throw notFound(call, userId);
        }
        int devices = jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, userId);
        long families = sessions.activeFamilies(userId);
        actions.record(call, ACTION, userId, "preview");
        return new Preview(userId, true, families, devices);
    }

    public Result revoke(SupportCall call, UUID userId) {
        Integer devices = transactions.execute(status -> {
            if (jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", userId).isEmpty()) {
                return null;
            }
            int deleted = sessions.revokeAllInDb(userId);
            actions.record(call, ACTION, userId, "ok");
            return deleted;
        });
        if (devices == null) {
            throw notFound(call, userId);
        }
        Instant validAfter = users.findTokensValidAfterById(userId).orElse(null);
        Long families = revokeInRedis(userId);
        return new Result(userId, false, validAfter, devices, families == null ? 0 : families,
                families == null ? "failed" : "ok");
    }

    /** Own transaction (autocommit): the refusal is recorded, nothing else changes (§5.3 rule 3). */
    private ApiException notFound(SupportCall call, UUID userId) {
        actions.record(call, ACTION, userId, ErrorCode.NOT_FOUND.name());
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Account not found");
    }

    /** {@code null} when every attempt failed (also used by SUP-T3, §3.3 rule 6). */
    Long revokeInRedis(UUID userId) {
        for (int attempt = 0; ; attempt++) {
            try {
                return sessions.revokeAllInRedis(userId);
            } catch (RuntimeException e) {
                if (attempt == RETRY_DELAYS_MILLIS.length) {
                    log.error("support_revoke_redis_failed userId={}", userId);
                    return null;
                }
                try {
                    Thread.sleep(RETRY_DELAYS_MILLIS[attempt]);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    log.error("support_revoke_redis_failed userId={}", userId);
                    return null;
                }
            }
        }
    }

    public record Preview(UUID userId, boolean preview, long activeFamilies, int devices) {
    }

    public record Result(UUID userId, boolean preview, Instant tokensValidAfter, int devicesDeleted, long familiesRevoked,
                         String redisCleanup) {
    }
}
