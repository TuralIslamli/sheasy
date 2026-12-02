package app.sheasy.auth;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.time.Duration;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

/** «Log out on all devices» (AUTH-04): rate limit, database in one transaction, then Redis after commit with retries. */
@Service
public class LogoutAllService {

    private static final Logger log = LoggerFactory.getLogger(LogoutAllService.class);

    static final int LIMIT = 5;
    static final Duration WINDOW = Duration.ofMinutes(60);
    /** Pauses before the 2nd, 3rd and 4th Redis attempt (rule 4). */
    static final long[] RETRY_DELAYS_MILLIS = {100, 500, 2000};

    private final AuthRateLimitService rateLimits;
    private final SessionService sessions;

    public LogoutAllService(AuthRateLimitService rateLimits, SessionService sessions) {
        this.rateLimits = rateLimits;
        this.sessions = sessions;
    }

    public void logoutAll(UUID userId) {
        rateLimits.hit("logoutall:user:" + userId, LIMIT, WINDOW, RateLimitReason.LOGOUT_ALL, ErrorCode.RATE_LIMITED);
        int devices = sessions.revokeAllInDb(userId); // committed when this returns
        long families = revokeInRedis(userId);
        log.info("sessions_revoked_all userId={} families={} devices={}", userId, families, devices);
    }

    private long revokeInRedis(UUID userId) {
        for (int attempt = 0; ; attempt++) {
            try {
                return sessions.revokeAllInRedis(userId);
            } catch (RuntimeException e) {
                if (attempt == RETRY_DELAYS_MILLIS.length) {
                    // tokens_valid_after already blocks access tokens; a repeated call finishes the revocation.
                    log.error("logout_all_revoke_failed userId={}", userId);
                    throw new ApiException(HttpStatus.INTERNAL_SERVER_ERROR, ErrorCode.INTERNAL_ERROR, "Internal error");
                }
                sleep(RETRY_DELAYS_MILLIS[attempt]);
            }
        }
    }

    private static void sleep(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
