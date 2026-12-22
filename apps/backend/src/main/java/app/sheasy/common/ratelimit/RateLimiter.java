package app.sheasy.common.ratelimit;

import app.sheasy.common.error.ErrorCode;
import java.time.Duration;
import java.util.List;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Fixed-window counters in Redis (INCRBY + PEXPIRE when the key has no TTL, one atomic script).
 * Not on {@code count == amount}: a key holding 0 (an earlier {@code amount = 0}) would restart its window (TECH-51).
 * <p>
 * Keys must not contain raw PII: build them from {@code PiiHasher} values (data-models §10).
 * If Redis is unavailable the call fails and the request ends with {@code 500} (fail closed).
 */
@Component
public class RateLimiter {

    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> INCREMENT = new DefaultRedisScript<>("""
            local count = redis.call('INCRBY', KEYS[1], ARGV[2])
            local ttl = redis.call('PTTL', KEYS[1])
            if ttl < 0 then
              redis.call('PEXPIRE', KEYS[1], ARGV[1])
              ttl = tonumber(ARGV[1])
            end
            return {count, ttl}
            """, List.class);

    private final StringRedisTemplate redis;

    public RateLimiter(StringRedisTemplate redis) {
        this.redis = redis;
    }

    /** Counts one hit for {@code key}; the hit that exceeds {@code limit} within {@code window} is rejected. */
    public Decision hit(String key, int limit, Duration window) {
        return hit(key, 1, limit, window);
    }

    /** Counts {@code amount} hits at once (e.g. items returned); allowed while the window's total is ≤ {@code limit}. */
    public Decision hit(String key, long amount, long limit, Duration window) {
        List<?> result = redis.execute(INCREMENT, List.of(key), Long.toString(window.toMillis()), Long.toString(amount));
        long count = ((Number) result.get(0)).longValue();
        long ttlMillis = ((Number) result.get(1)).longValue();
        long retryAfterSeconds = Math.max(1, (ttlMillis + 999) / 1000);
        return new Decision(count <= limit, count, retryAfterSeconds);
    }

    /** Like {@link #hit} but throws {@code 429} with {@code Retry-After} when the limit is exceeded. */
    public void enforce(String key, int limit, Duration window, ErrorCode code) {
        Decision decision = hit(key, limit, window);
        if (!decision.allowed()) {
            throw new RateLimitExceededException(code, decision.retryAfterSeconds());
        }
    }

    public void enforce(String key, int limit, Duration window) {
        enforce(key, limit, window, ErrorCode.RATE_LIMITED);
    }

    public record Decision(boolean allowed, long count, long retryAfterSeconds) {
    }
}
