package app.sheasy.security;

import app.sheasy.common.ratelimit.RateLimiter;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.time.Duration;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * TECH-09 (Leyla CLIENT-01 F-2), release-1 §6.4 rule 9: one bucket of 300 requests per minute per authenticated user,
 * counted before the endpoint's own limits and before the body is read. Anonymous requests are not counted. Fixed window
 * in Redis, fail closed (as {@code rl:devices}); {@code 429 RATE_LIMITED} without details through the exception handler.
 */
@Component
public class UserRequestLimit implements HandlerInterceptor, WebMvcConfigurer {

    static final int REQUESTS_PER_MINUTE = 300;

    private final RateLimiter rateLimiter;

    UserRequestLimit(RateLimiter rateLimiter) {
        this.rateLimiter = rateLimiter;
    }

    @Override
    public void addInterceptors(InterceptorRegistry interceptors) {
        interceptors.addInterceptor(this).addPathPatterns("/v1/**");
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication != null && authentication.getPrincipal() instanceof AuthenticatedUser user) {
            rateLimiter.enforce("rl:api:" + user.userId(), REQUESTS_PER_MINUTE, Duration.ofMinutes(1));
        }
        return true;
    }
}
