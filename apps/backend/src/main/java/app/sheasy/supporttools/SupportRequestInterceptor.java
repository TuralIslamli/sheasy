package app.sheasy.supporttools;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.ratelimit.SlidingWindowCounter;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * Runs before the body of every support controller is read (specs/support-tools.md §2.4 rules 4, 7, 11):
 * <ol>
 *   <li>the request arrived on the support port (second line behind {@link SupportPortGuardFilter}: the handler of this
 *       package was matched, however the path was spelled) — else {@code 404};</li>
 *   <li>{@code X-Support-Actor} in {@code SUPPORT_ACTORS} and {@code X-Support-Ticket} — else {@code 400}, no audit row;</li>
 *   <li>rolling limits {@code sup:rl:{actor}} 60/h and {@code sup:rl:all} 100/h — else {@code 429}; Redis down → 500.</li>
 * </ol>
 */
@Component
public class SupportRequestInterceptor implements HandlerInterceptor, WebMvcConfigurer {

    private static final Logger log = LoggerFactory.getLogger(SupportRequestInterceptor.class);

    static final String ACTOR_HEADER = "X-Support-Actor";
    static final String TICKET_HEADER = "X-Support-Ticket";
    static final Pattern TICKET = Pattern.compile("^[0-9]{4}-[0-9]{3,5}$");
    static final int ACTOR_LIMIT = 60;
    static final int ALL_LIMIT = 100;
    static final Duration WINDOW = Duration.ofMinutes(60);

    private final SupportPort supportPort;
    private final SupportProperties properties;
    private final SlidingWindowCounter counter;

    public SupportRequestInterceptor(SupportPort supportPort, SupportProperties properties, SlidingWindowCounter counter) {
        this.supportPort = supportPort;
        this.properties = properties;
        this.counter = counter;
    }

    @Override
    public void addInterceptors(InterceptorRegistry interceptors) {
        interceptors.addInterceptor(this);
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        if (!(handler instanceof HandlerMethod method) || !isSupportHandler(method.getBeanType())) {
            return true;
        }
        if (!supportPort.matches(request.getLocalPort())) {
            log.warn("support_rejected reason={}", "wrong_port");
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Resource not found");
        }
        String actor = request.getHeader(ACTOR_HEADER);
        String ticket = request.getHeader(TICKET_HEADER);
        List<Map<String, String>> fields = new ArrayList<>();
        if (actor == null || actor.isBlank()) {
            fields.add(field("actor", "required"));
        } else if (!SupportProperties.ACTOR.matcher(actor).matches()) {
            fields.add(field("actor", "invalid"));
        } else if (!properties.actors().contains(actor)) {
            fields.add(field("actor", "not_allowed"));
        }
        if (ticket == null || ticket.isBlank()) {
            fields.add(field("ticket", "required"));
        } else if (!TICKET.matcher(ticket).matches()) {
            fields.add(field("ticket", "invalid"));
        }
        if (!fields.isEmpty()) {
            log.warn("support_rejected reason={}", fields.get(0).get("field"));
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid",
                    Map.of("fields", fields));
        }
        limit("sup:rl:" + actor, ACTOR_LIMIT);
        limit("sup:rl:all", ALL_LIMIT);
        request.setAttribute(SupportCall.ATTRIBUTE, new SupportCall(actor, ticket));
        return true;
    }

    /** A {@code 400} after the headers passed (body, content type, path variable) has no audit row (§5.3 rule 4). */
    @Override
    public void afterCompletion(HttpServletRequest request, HttpServletResponse response, Object handler, Exception ex) {
        if (request.getAttribute(SupportCall.ATTRIBUTE) instanceof SupportCall call && !call.recorded()
                && response.getStatus() == HttpStatus.BAD_REQUEST.value()) {
            log.warn("support_rejected reason={}", "body");
        }
    }

    /** This package and its subpackages (not a sibling such as {@code supporttoolsx}). */
    static boolean isSupportHandler(Class<?> beanType) {
        String own = SupportRequestInterceptor.class.getPackageName();
        String name = beanType.getPackageName();
        return name.equals(own) || name.startsWith(own + ".");
    }

    private void limit(String key, int limit) {
        SlidingWindowCounter.Decision decision = counter.hit(key, limit, WINDOW);
        if (!decision.allowed()) {
            log.warn("support_rejected reason={}", "rate_limited");
            throw new RateLimitExceededException(ErrorCode.RATE_LIMITED, decision.retryAfterSeconds());
        }
    }

    private static Map<String, String> field(String name, String code) {
        Map<String, String> field = new LinkedHashMap<>();
        field.put("field", name);
        field.put("code", code);
        return field;
    }
}
