package app.sheasy.security;

import app.sheasy.common.logging.SafeThrowable;
import app.sheasy.common.ratelimit.RateLimiter;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataAccessException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * TECH-09 (Leyla CLIENT-01 F-2), release-1 §6.4 rule 9: one bucket of 300 requests per minute per authenticated user,
 * counted before the endpoint's own limits and before the body is read. Anonymous requests are not counted. Fixed window
 * in Redis; {@code 429 RATE_LIMITED} without details through the exception handler.
 * <p>
 * Fail open, unlike the other limiters (Leyla TECH-17/09 F-1): this limit guards every authenticated route, so a Redis
 * outage must not take the whole API down. The miss is counted in {@code sheasy.ratelimit.api.fail_open} and logged.
 */
@Component
public class UserRequestLimit implements HandlerInterceptor, WebMvcConfigurer {

    static final int REQUESTS_PER_MINUTE = 300;
    static final String FAIL_OPEN = "sheasy.ratelimit.api.fail_open";
    private static final Logger log = LoggerFactory.getLogger(UserRequestLimit.class);

    private final RateLimiter rateLimiter;
    private final MeterRegistry registry;

    UserRequestLimit(RateLimiter rateLimiter, ObjectProvider<MeterRegistry> registry) {
        this.rateLimiter = rateLimiter;
        // Without an actuator metrics registry the counter is still kept in memory (as PublicGetLimit).
        this.registry = registry.getIfAvailable(SimpleMeterRegistry::new);
    }

    @Override
    public void addInterceptors(InterceptorRegistry interceptors) {
        interceptors.addInterceptor(this).addPathPatterns("/v1/**");
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication != null && authentication.getPrincipal() instanceof AuthenticatedUser user) {
            try {
                rateLimiter.enforce("rl:api:" + user.userId(), REQUESTS_PER_MINUTE, Duration.ofMinutes(1));
            } catch (DataAccessException e) {
                Counter.builder(FAIL_OPEN).register(registry).increment();
                log.warn("Per-user request limit skipped, Redis unavailable: {}", SafeThrowable.describe(e));
            }
        }
        return true;
    }

    MeterRegistry registry() {
        return registry;
    }
}
