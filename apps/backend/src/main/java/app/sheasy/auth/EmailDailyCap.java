package app.sheasy.auth;

import java.time.Clock;
import java.time.Duration;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

/**
 * Global daily email cap (AUTH-01 rules 7–8). Counter {@code otp:mail:global:{yyyy-MM-dd}} per local day (Asia/Baku),
 * incremented only after the provider accepted an email. Effective cap = Redis {@code cfg:email_daily_cap} when it holds
 * an integer 1–100000, else {@code EMAIL_DAILY_CAP}; re-read at most every 60 s (F-04, raise without deploy).
 */
@Component
public class EmailDailyCap {

    private static final Logger log = LoggerFactory.getLogger(EmailDailyCap.class);

    static final String OVERRIDE_KEY = "cfg:email_daily_cap";
    static final Duration CACHE_TTL = Duration.ofSeconds(60);
    private static final Duration COUNTER_TTL = Duration.ofHours(48);
    private static final int MAX_OVERRIDE = 100_000;

    private final StringRedisTemplate redis;
    private final Clock clock;
    private final ZoneId zone;
    private final int configuredCap;

    private volatile Cached cached;

    public EmailDailyCap(StringRedisTemplate redis, Clock clock, ZoneId businessZone, AuthLimits limits) {
        this.redis = redis;
        this.clock = clock;
        this.zone = businessZone;
        this.configuredCap = limits.emailDailyCap();
    }

    public int effectiveCap() {
        Cached current = cached;
        long now = clock.millis();
        if (current == null || now - current.readAtMillis() >= CACHE_TTL.toMillis()) {
            current = new Cached(readOverride(), now);
            cached = current;
        }
        return current.cap();
    }

    /** Forgets the cached override (tests; the next call re-reads Redis). */
    public void invalidateCache() {
        cached = null;
    }

    public long sentToday() {
        String value = redis.opsForValue().get(counterKey(today()));
        return value == null ? 0 : Long.parseLong(value);
    }

    /** Counts one accepted email and raises the 50 % / 100 % alerts at most once per local day. */
    public void recordSent() {
        LocalDate today = today();
        String key = counterKey(today);
        Long count = redis.opsForValue().increment(key);
        redis.expire(key, COUNTER_TTL);
        int cap = effectiveCap();
        if (count != null && count >= (cap + 1) / 2 && firstAlert(today, 50)) {
            log.warn("email_daily_cap level={}", 50);
        }
        if (count != null && count >= cap && firstAlert(today, 100)) {
            log.error("email_daily_cap level={}", 100);
        }
    }

    /** Seconds until the next local midnight (≥ 1), the {@code Retry-After} of the global cap. */
    public long secondsUntilLocalMidnight() {
        ZonedDateTime now = ZonedDateTime.now(clock.withZone(zone));
        ZonedDateTime midnight = now.toLocalDate().plusDays(1).atStartOfDay(zone);
        return Math.max(1, Duration.between(now, midnight).toSeconds());
    }

    private boolean firstAlert(LocalDate day, int level) {
        return Boolean.TRUE.equals(
                redis.opsForValue().setIfAbsent("otp:mail:global:alert:" + day + ":" + level, "1", COUNTER_TTL));
    }

    private int readOverride() {
        String value = redis.opsForValue().get(OVERRIDE_KEY);
        if (value != null) {
            try {
                int override = Integer.parseInt(value.trim());
                if (override >= 1 && override <= MAX_OVERRIDE) {
                    return override;
                }
            } catch (NumberFormatException ignored) {
                // Not an integer: the configured cap applies.
            }
        }
        return configuredCap;
    }

    private LocalDate today() {
        return LocalDate.now(clock.withZone(zone));
    }

    private static String counterKey(LocalDate day) {
        return "otp:mail:global:" + day;
    }

    private record Cached(int cap, long readAtMillis) {
    }
}
