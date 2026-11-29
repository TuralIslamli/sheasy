package app.sheasy.common.web;

import static net.logstash.logback.argument.StructuredArguments.kv;

import app.sheasy.common.crypto.PiiHasher;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Outermost filter: assigns the W3C {@code traceId} (request attribute + MDC), resolves the client IP and writes
 * one access-log line per request.
 * <p>
 * The access log records method, path, status, duration and {@code ipHash} only: no query string (for any route,
 * which covers {@code GET /v1/clients?query=…}, D-48), no headers, no bodies, no raw IP.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE + 10)
public class RequestLoggingFilter extends OncePerRequestFilter {

    private static final Logger accessLog = LoggerFactory.getLogger("app.sheasy.access");

    private final ClientIpResolver clientIpResolver;
    private final PiiHasher piiHasher;

    public RequestLoggingFilter(ClientIpResolver clientIpResolver, PiiHasher piiHasher) {
        this.clientIpResolver = clientIpResolver;
        this.piiHasher = piiHasher;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String traceId = RequestContext.newTraceId();
        request.setAttribute(RequestContext.TRACE_ID_ATTRIBUTE, traceId);
        String clientIp = clientIpResolver.resolve(request);
        request.setAttribute(RequestContext.CLIENT_IP_ATTRIBUTE, clientIp);
        MDC.put(RequestContext.MDC_TRACE_ID, traceId);
        long started = System.nanoTime();
        try {
            chain.doFilter(request, response);
        } finally {
            accessLog.info("{} {} {} {} {}",
                    kv("method", request.getMethod()),
                    kv("path", request.getRequestURI()),
                    kv("status", response.getStatus()),
                    kv("durationMs", (System.nanoTime() - started) / 1_000_000),
                    kv("ipHash", piiHasher.hash(clientIp)));
            MDC.remove(RequestContext.MDC_TRACE_ID);
        }
    }
}
