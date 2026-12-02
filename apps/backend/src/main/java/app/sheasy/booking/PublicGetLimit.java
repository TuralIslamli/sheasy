package app.sheasy.booking;

import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.ratelimit.RateLimiter;
import app.sheasy.common.web.RequestContext;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.HandlerMapping;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * L6 for the public master routes (release-1 §6.13 rules 6 and 11, BOOKING-01 rules 8–9). An interceptor, so every
 * request is counted before its parameters are parsed, also one that ends in {@code 400}.
 * <p>
 * Profile requests with a valid {@code X-Internal-Key} (constant-time compare) use one bucket of 600 per minute for the
 * whole web server instead of the per-IP bucket; a wrong key falls back to L6 and counts
 * {@code internal_key_invalid_total}. Slots are always per IP. The header value is never logged or stored.
 */
@Component
public class PublicGetLimit implements HandlerInterceptor, WebMvcConfigurer {

    static final String INTERNAL_KEY_HEADER = "X-Internal-Key";
    static final String INTERNAL_KEY_INVALID = "internal.key.invalid";
    static final String INTERNAL_BUCKET = "rl:public:get:internal";
    static final int INTERNAL_PER_MINUTE = 600;
    private static final String PROFILE_PATTERN = "/v1/public/masters/{slug}";

    private final RateLimiter rateLimiter;
    private final PiiHasher hasher;
    private final int perMinute;
    private final byte[] internalKey;
    private final MeterRegistry registry;

    PublicGetLimit(RateLimiter rateLimiter, PiiHasher hasher, @Value("${sheasy.public-get-per-minute}") int perMinute,
                   @Value("${sheasy.web-internal-key}") String internalKey, ObjectProvider<MeterRegistry> registry) {
        this.rateLimiter = rateLimiter;
        this.hasher = hasher;
        this.perMinute = perMinute;
        this.internalKey = internalKey.getBytes(StandardCharsets.UTF_8);
        // Without an actuator metrics registry the counter is still kept in memory (as AuthMetrics).
        this.registry = registry.getIfAvailable(SimpleMeterRegistry::new);
    }

    @Override
    public void addInterceptors(InterceptorRegistry interceptors) {
        interceptors.addInterceptor(this).addPathPatterns(PROFILE_PATTERN, "/v1/public/masters/{slug}/slots");
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        String key = PROFILE_PATTERN.equals(request.getAttribute(HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE))
                ? request.getHeader(INTERNAL_KEY_HEADER) : null;
        if (key != null && MessageDigest.isEqual(key.getBytes(StandardCharsets.UTF_8), internalKey)) {
            rateLimiter.enforce(INTERNAL_BUCKET, INTERNAL_PER_MINUTE, Duration.ofMinutes(1));
            return true;
        }
        if (key != null) {
            Counter.builder(INTERNAL_KEY_INVALID).register(registry).increment();
        }
        // Same bucket as GET /v1/public/legal (data-models §14 rl:public:get:{ipHash}).
        rateLimiter.enforce("rl:public:get:" + hasher.hash(RequestContext.clientIp(request)), perMinute, Duration.ofMinutes(1));
        return true;
    }

    MeterRegistry registry() {
        return registry;
    }
}
