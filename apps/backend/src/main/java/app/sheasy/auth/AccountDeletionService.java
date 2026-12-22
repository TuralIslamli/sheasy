package app.sheasy.auth;

import app.sheasy.auth.email.EmailTemplates;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Permanent account deletion (PROFILE-04, release-1 §6.15, D-46): confirmation, one database transaction, then Redis
 * after commit with retries as {@link LogoutAllService}. Logs only user and business ids.
 */
@Service
public class AccountDeletionService {

    private static final Logger log = LoggerFactory.getLogger(AccountDeletionService.class);

    private static final Duration DAY = Duration.ofHours(24);
    private static final Duration SOCIAL_WINDOW = Duration.ofMinutes(15);
    /** SUP-T8: no deletion this long after a change of the account email (a thief who took the mailbox, runbook §8). */
    public static final Duration EMAIL_CHANGE_LOCK = Duration.ofDays(7);
    /** Pauses before the 2nd, 3rd and 4th Redis attempt after commit, as {@link LogoutAllService}. */
    static final long[] RETRY_DELAYS_MILLIS = {100, 500, 2000};

    private final EmailCodeService codes;
    private final AuthRateLimitService rateLimits;
    private final AuthLimits limits;
    private final SessionService sessions;
    private final PiiHasher hasher;
    private final StringRedisTemplate redis;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate tx;
    private final Clock clock;

    public AccountDeletionService(EmailCodeService codes, AuthRateLimitService rateLimits, AuthLimits limits,
                                  SessionService sessions, PiiHasher hasher, StringRedisTemplate redis, JdbcTemplate jdbc,
                                  TransactionTemplate tx, Clock clock) {
        this.codes = codes;
        this.rateLimits = rateLimits;
        this.limits = limits;
        this.sessions = sessions;
        this.hasher = hasher;
        this.redis = redis;
        this.jdbc = jdbc;
        this.tx = tx;
        this.clock = clock;
    }

    /** Rule 1: a code to the account email; the challenge stores the caller's id. */
    public EmailCodeService.StartedChallenge requestCode(UUID userId, AppLocale locale, String clientIp) {
        rateLimits.hit("otp:user:account_deletion:" + userId, limits.userDaily(), DAY, RateLimitReason.USER_DAILY,
                ErrorCode.OTP_SEND_LIMIT);
        requireNoRecentEmailChange(userId); // no code is sent while deletion is locked
        String email = jdbc.query("SELECT email FROM users WHERE id = ?", (rs, row) -> rs.getString("email"), userId)
                .stream().findFirst().orElseThrow(AccountDeletionService::unauthorized);
        EmailCodeService.SendClaim claim = codes.claimSend(CodePurpose.account_deletion, email, clientIp);
        return codes.send(claim, email, Map.of("userId", userId.toString()),
                code -> EmailTemplates.accountDeletion(email, locale, code));
    }

    /** Rules 2, 3, 4, 5: code variant. Nothing is deleted unless the code is right. */
    public void deleteByCode(UUID userId, UUID challengeId, String code, String clientIp) {
        requireNoRecentEmailChange(userId); // before the code: the challenge stays untouched
        codes.verify(challengeId, code, CodePurpose.account_deletion, userId, clientIp); // consumes the challenge
        revokeStoredAppleTokens(userId);
        delete(userId, () -> { });
    }

    /**
     * SUP-T4 (specs/support-tools.md §3.5 rule 4): the in-app deletion without the code. {@code inTransaction} runs in the
     * delete transaction (the support audit row: no deletion without its row, no row without the deletion). A user that
     * is already gone is {@code 404 NOT_FOUND}; a recent email change is {@code 409 DELETE_LOCKED_RECENT_EMAIL_CHANGE}.
     */
    public Deletion deleteBySupport(UUID userId, Runnable inTransaction) {
        requireNoRecentEmailChange(userId);
        revokeStoredAppleTokens(userId);
        try {
            return delete(userId, inTransaction);
        } catch (ApiException e) {
            if (e.code() == ErrorCode.UNAUTHORIZED) { // deleted by a parallel request; rolled back
                throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Account not found");
            }
            throw e;
        }
    }

    /**
     * Rules 2a, 2b: Apple variant. Rate limit and «no Apple identity» are checked here; the token checks, the exchange of
     * {@code authorizationCode} and the revocation come with AUTH-02.
     */
    public void deleteByApple(UUID userId, String identityToken, String authorizationCode, String rawNonce, String clientIp) {
        rateLimits.hit("social:ip:" + hasher.hash(clientIp), limits.socialIp15Min(), SOCIAL_WINDOW, RateLimitReason.SOCIAL_IP,
                ErrorCode.RATE_LIMITED);
        requireNoRecentEmailChange(userId);
        if (jdbc.queryForList("SELECT 1 FROM auth_identities WHERE user_id = ? AND provider = 'apple'", userId).isEmpty()) {
            log.warn("deletion_reauth_failed reason=no_identity userId={}", userId);
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.REAUTH_FAILED, "Re-authentication failed");
        }
        // shortcut: AUTH-02 verifies the token (AppleIdentityTokenVerifier), exchanges and revokes, then calls delete(userId).
        // Until AUTH-02 no Apple identity can be created, so this fail-closed branch is unreachable in production.
        throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, ErrorCode.PROVIDER_UNAVAILABLE, "Provider unavailable");
    }

    /**
     * SUP-T8: {@code 409 DELETE_LOCKED_RECENT_EMAIL_CHANGE} with {@code details.lockedUntil} (UTC) while the last change
     * of the account email is younger than {@link #EMAIL_CHANGE_LOCK}.
     */
    public void requireNoRecentEmailChange(UUID userId) {
        Instant now = clock.instant();
        Timestamp last = jdbc.queryForObject("SELECT max(changed_at) FROM email_change_log WHERE user_id = ? AND changed_at > ?",
                Timestamp.class, userId, Timestamp.from(now.minus(EMAIL_CHANGE_LOCK)));
        if (last != null) {
            Instant until = last.toInstant().plus(EMAIL_CHANGE_LOCK);
            log.info("deletion_locked reason=recent_email_change userId={}", userId);
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.DELETE_LOCKED_RECENT_EMAIL_CHANGE,
                    "Account deletion is locked after a recent email change", Map.of("lockedUntil", until.toString()));
        }
    }

    /** Rule 3 (best effort, never fails the deletion). */
    void revokeStoredAppleTokens(UUID userId) {
        // shortcut: AUTH-02 adds AppleTokenRevoker.revoke(userId) here and logs apple_revoke{result}; before AUTH-02 no
        // Apple identity or token can exist.
    }

    /** Rules 4, 5, 8. */
    Deletion delete(UUID userId, Runnable inTransaction) {
        List<UUID> businesses = tx.execute(status -> {
            // SUP-T8 again under the user row lock: a change-email (it locks the same row) committed after the early check.
            // NO KEY UPDATE still waits for change-email's FOR UPDATE but not for FK checks (KEY SHARE) from inserts that
            // lock the business first, so it cannot deadlock with appointment creation.
            jdbc.queryForList("SELECT 1 FROM users WHERE id = ? FOR NO KEY UPDATE", userId);
            requireNoRecentEmailChange(userId);
            List<UUID> owned = jdbc.query("SELECT b.id FROM businesses b JOIN business_members m ON m.business_id = b.id "
                    + "WHERE m.user_id = ? AND m.role = 'owner' FOR UPDATE OF b", (rs, row) -> rs.getObject("id", UUID.class),
                    userId);
            // FK cascades remove the business data; business_slugs.business_id becomes NULL (slugs stay reserved, D-76).
            owned.forEach(id -> jdbc.update("DELETE FROM businesses WHERE id = ?", id));
            if (jdbc.update("DELETE FROM users WHERE id = ?", userId) == 0) {
                throw unauthorized(); // already deleted by a parallel request; rolled back
            }
            inTransaction.run();
            return owned;
        });
        boolean redisCleaned = cleanRedis(userId);
        log.info("user_deleted userId={} businessId={}", userId,
                String.join(",", businesses.stream().map(UUID::toString).toList()));
        return new Deletion(businesses, redisCleaned);
    }

    /**
     * Rule 5 after commit. When all attempts fail the deletion still answers 204: without the users row every access and
     * refresh token is already rejected (JWT filter, D-83), and a repeated call would only get 401.
     */
    private boolean cleanRedis(UUID userId) {
        for (int attempt = 0; ; attempt++) {
            try {
                sessions.revokeAllInRedis(userId);
                redis.delete(List.of("otp:user:account_deletion:" + userId, "otp:user:email_change:" + userId,
                        "logoutall:user:" + userId, "slugchk:" + userId)); // slugchk: as runbook §6.4 (TECH-28)
                return true;
            } catch (RuntimeException e) {
                if (attempt == RETRY_DELAYS_MILLIS.length) {
                    log.error("account_deletion_redis_cleanup_failed userId={}", userId);
                    return false;
                }
                try {
                    Thread.sleep(RETRY_DELAYS_MILLIS[attempt]);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    log.error("account_deletion_redis_cleanup_failed userId={}", userId);
                    return false;
                }
            }
        }
    }

    /** Owned businesses that were deleted; {@code redisCleaned} false when every Redis attempt failed. */
    public record Deletion(List<UUID> businessIds, boolean redisCleaned) {
    }

    private static ApiException unauthorized() {
        return new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.UNAUTHORIZED, "Authentication required");
    }
}
