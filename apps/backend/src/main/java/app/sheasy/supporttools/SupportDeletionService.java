package app.sheasy.supporttools;

import app.sheasy.auth.AccountDeletionService;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.PiiMasker;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.ratelimit.SlidingWindowCounter;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/**
 * SUP-T4 {@code delete-account} (specs/support-tools.md §3.5): the in-app deletion (PROFILE-04) without the code, with the
 * 7-day lock after an email change (SUP-T8) and the limit {@code sup:rl:delete} (§2.4 rule 7). Counts only, no names.
 */
@Service
public class SupportDeletionService {

    private static final Logger log = LoggerFactory.getLogger(SupportDeletionService.class);
    static final String ACTION = "delete_account";
    static final String DELETE_LIMIT_KEY = "sup:rl:delete";
    static final int DELETE_LIMIT = 5;
    static final Duration DELETE_WINDOW = Duration.ofHours(24);

    private final AccountDeletionService deletions;
    private final SupportActionLog actions;
    private final SlidingWindowCounter counter;
    private final JdbcTemplate jdbc;
    private final Clock clock;

    public SupportDeletionService(AccountDeletionService deletions, SupportActionLog actions, SlidingWindowCounter counter,
                                  JdbcTemplate jdbc, Clock clock) {
        this.deletions = deletions;
        this.actions = actions;
        this.counter = counter;
        this.jdbc = jdbc;
        this.clock = clock;
    }

    public Object delete(SupportCall call, UUID userId, boolean confirm) {
        if (confirm) {
            // Executed deletions only (previews and refusals do not count); Redis down → 500 before anything is deleted.
            SlidingWindowCounter.Decision decision = counter.check(DELETE_LIMIT_KEY, DELETE_LIMIT, DELETE_WINDOW);
            if (!decision.allowed()) {
                log.warn("support_rejected reason={}", "rate_limited");
                throw new RateLimitExceededException(ErrorCode.RATE_LIMITED, decision.retryAfterSeconds());
            }
        }
        List<Map<String, Object>> rows = jdbc.queryForList("SELECT u.email, b.id AS business_id, b.slug FROM users u "
                + "LEFT JOIN business_members m ON m.user_id = u.id AND m.role = 'owner' "
                + "LEFT JOIN businesses b ON b.id = m.business_id WHERE u.id = ?", userId);
        if (rows.isEmpty()) {
            throw refused(call, userId, new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Account not found"));
        }
        if (!confirm) {
            try {
                deletions.requireNoRecentEmailChange(userId);
            } catch (ApiException e) {
                throw refused(call, userId, e);
            }
            UUID businessId = (UUID) rows.get(0).get("business_id");
            Counts counts = new Counts(count("clients", businessId), count("appointments", businessId),
                    count("services", businessId));
            actions.record(call, ACTION, userId, "preview");
            return new Preview(userId, true, businessId, (String) rows.get(0).get("slug"),
                    PiiMasker.maskEmail((String) rows.get(0).get("email")),
                    jdbc.queryForList("SELECT DISTINCT provider FROM auth_identities WHERE user_id = ? ORDER BY provider",
                            String.class, userId), counts);
        }
        AccountDeletionService.Deletion deletion;
        try {
            deletion = deletions.deleteBySupport(userId, () -> actions.record(call, ACTION, userId, "ok"));
        } catch (ApiException e) {
            throw e.status().is4xxClientError() ? refused(call, userId, e) : e;
        }
        Instant deletedAt = clock.instant();
        try {
            counter.add(DELETE_LIMIT_KEY, DELETE_WINDOW);
        } catch (RuntimeException e) {
            // The account is already gone; failing the answer would hide that. The next confirm fails closed on check().
            log.error("support_delete_limit_record_failed userId={}", userId);
        }
        return new Result(userId, false, deletedAt, deletion.businessIds().stream().findFirst().orElse(null),
                deletion.redisCleaned() ? "ok" : "failed");
    }

    private int count(String table, UUID businessId) {
        return businessId == null ? 0
                : jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE business_id = ?", Integer.class, businessId);
    }

    /** Own transaction (autocommit): the refusal is recorded, nothing else changes (§5.3 rule 3). */
    private ApiException refused(SupportCall call, UUID userId, ApiException error) {
        actions.record(call, ACTION, userId, error.code().name());
        return error;
    }

    public record Counts(int clients, int appointments, int services) {
    }

    public record Preview(UUID userId, boolean preview, UUID businessId, String slug, String emailMasked,
                          List<String> linkedProviders, Counts counts) {
    }

    public record Result(UUID userId, boolean preview, Instant deletedAt, UUID businessId, String redisCleanup) {
    }
}
