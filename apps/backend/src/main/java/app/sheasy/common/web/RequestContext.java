package app.sheasy.common.web;

import jakarta.servlet.http.HttpServletRequest;
import java.util.UUID;

/** Per-request values set by {@link RequestLoggingFilter}. */
public final class RequestContext {

    public static final String TRACE_ID_ATTRIBUTE = RequestContext.class.getName() + ".traceId";
    public static final String CLIENT_IP_ATTRIBUTE = RequestContext.class.getName() + ".clientIp";
    public static final String MDC_TRACE_ID = "traceId";

    private RequestContext() {
    }

    /** W3C trace id: 32 lower-case hex chars, never all zeros (UUIDv4 has fixed non-zero version bits). */
    public static String newTraceId() {
        return UUID.randomUUID().toString().replace("-", "");
    }

    public static String traceId(HttpServletRequest request) {
        Object value = request.getAttribute(TRACE_ID_ATTRIBUTE);
        if (value instanceof String traceId) {
            return traceId;
        }
        String traceId = newTraceId();
        request.setAttribute(TRACE_ID_ATTRIBUTE, traceId);
        return traceId;
    }

    /** Client IP resolved by {@link ClientIpResolver}. Never log it raw: use {@code PiiHasher}. Limits use {@link #limitIp}. */
    public static String clientIp(HttpServletRequest request) {
        Object value = request.getAttribute(CLIENT_IP_ATTRIBUTE);
        return value instanceof String ip ? ip : request.getRemoteAddr();
    }

    /** The client IP as the key of IP-based rate limits: IPv6 aggregated to /64 ({@link ClientIpResolver#limitKey}). */
    public static String limitIp(HttpServletRequest request) {
        return ClientIpResolver.limitKey(clientIp(request));
    }
}
