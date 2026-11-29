package app.sheasy.common.ratelimit;

import java.time.Clock;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Rolling-window counters (sorted set of event times, one atomic script per call) for the auth limits of AUTH-01 rules
 * 5, 6 and 10. Time comes from the application {@link Clock}; the Redis TTL only removes idle keys.
 * Keys must not contain raw PII (data-models §14). Fail closed: if Redis is unavailable the request ends with 500.
 */
@Component
public class SlidingWindowCounter {

    /** Counts this event, then returns {count, retryAfterMillis} (retry is 0 while count ≤ limit). */
    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> HIT = new DefaultRedisScript<>("""
            local now = tonumber(ARGV[1])
            local window = tonumber(ARGV[2])
            local limit = tonumber(ARGV[3])
            redis.call('ZREMRANGEBYSCORE', KEYS[1], '-inf', now - window)
            redis.call('ZADD', KEYS[1], now, ARGV[4])
            redis.call('PEXPIRE', KEYS[1], window)
            local count = redis.call('ZCARD', KEYS[1])
            local retry = 0
            if count > limit then
              local entry = redis.call('ZRANGE', KEYS[1], count - limit, count - limit, 'WITHSCORES')
              retry = tonumber(entry[2]) + window - now
            end
            return {count, retry}
            """, List.class);

    /** Does not count; returns {count, retryAfterMillis} (retry is 0 while count < limit). */
    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> PEEK = new DefaultRedisScript<>("""
            local now = tonumber(ARGV[1])
            local window = tonumber(ARGV[2])
            local limit = tonumber(ARGV[3])
            redis.call('ZREMRANGEBYSCORE', KEYS[1], '-inf', now - window)
            local count = redis.call('ZCARD', KEYS[1])
            local retry = 0
            if count >= limit then
              local entry = redis.call('ZRANGE', KEYS[1], count - limit, count - limit, 'WITHSCORES')
              retry = tonumber(entry[2]) + window - now
            end
            return {count, retry}
            """, List.class);

    private static final RedisScript<Long> ADD = new DefaultRedisScript<>("""
            redis.call('ZADD', KEYS[1], ARGV[1], ARGV[3])
            redis.call('PEXPIRE', KEYS[1], ARGV[2])
            return 1
            """, Long.class);

    private final StringRedisTemplate redis;
    private final Clock clock;

    public SlidingWindowCounter(StringRedisTemplate redis, Clock clock) {
        this.redis = redis;
        this.clock = clock;
    }

    /** Counts one event; allowed while the number of events in the window (this one included) is ≤ {@code limit}. */
    public Decision hit(String key, int limit, Duration window) {
        return decision(redis.execute(HIT, List.of(key), now(), millis(window), Integer.toString(limit), member()), false, limit);
    }

    /** Does not count; allowed while the number of events in the window is < {@code limit}. */
    public Decision check(String key, int limit, Duration window) {
        return decision(redis.execute(PEEK, List.of(key), now(), millis(window), Integer.toString(limit)), true, limit);
    }

    /** Counts one event without a decision (e.g. after the guarded action succeeded). */
    public void add(String key, Duration window) {
        redis.execute(ADD, List.of(key), now(), millis(window), member());
    }

    private static Decision decision(List<?> result, boolean peek, int limit) {
        long count = ((Number) result.get(0)).longValue();
        long retryMillis = ((Number) result.get(1)).longValue();
        boolean allowed = peek ? count < limit : count <= limit;
        return new Decision(allowed, count, Math.max(1, (retryMillis + 999) / 1000));
    }

    private String now() {
        return Long.toString(clock.millis());
    }

    private static String millis(Duration window) {
        return Long.toString(window.toMillis());
    }

    private static String member() {
        return UUID.randomUUID().toString();
    }

    public record Decision(boolean allowed, long count, long retryAfterSeconds) {
    }
}
