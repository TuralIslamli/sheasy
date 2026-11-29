package app.sheasy.auth;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.ratelimit.SlidingWindowCounter;
import java.time.Duration;
import org.springframework.stereotype.Service;

/**
 * Every auth {@code 429} goes through here (AUTH-01 rule 19b; also AUTH-02/03/04 and PROFILE-04), so each one
 * increments {@code auth_rate_limited_total{reason}}.
 */
@Service
public class AuthRateLimitService {

    private final SlidingWindowCounter counter;
    private final AuthMetrics metrics;

    public AuthRateLimitService(SlidingWindowCounter counter, AuthMetrics metrics) {
        this.counter = counter;
        this.metrics = metrics;
    }

    /** Counts this request (rejected requests count too) and rejects when the window holds more than {@code limit}. */
    public void hit(String key, int limit, Duration window, RateLimitReason reason, ErrorCode code) {
        SlidingWindowCounter.Decision decision = counter.hit(key, limit, window);
        if (!decision.allowed()) {
            reject(reason, code, decision.retryAfterSeconds());
        }
    }

    /** Counts this request and returns the decision without rejecting (for several windows checked together). */
    public SlidingWindowCounter.Decision count(String key, int limit, Duration window) {
        return counter.hit(key, limit, window);
    }

    /** Rejects when the window already holds {@code limit} events; counts nothing. */
    public void check(String key, int limit, Duration window, RateLimitReason reason, ErrorCode code) {
        SlidingWindowCounter.Decision decision = counter.check(key, limit, window);
        if (!decision.allowed()) {
            reject(reason, code, decision.retryAfterSeconds());
        }
    }

    public void record(String key, Duration window) {
        counter.add(key, window);
    }

    public RateLimitExceededException reject(RateLimitReason reason, ErrorCode code, long retryAfterSeconds) {
        metrics.rateLimited(reason);
        throw new RateLimitExceededException(code, retryAfterSeconds);
    }
}
