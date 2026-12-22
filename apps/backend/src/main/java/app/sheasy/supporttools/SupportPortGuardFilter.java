package app.sheasy.supporttools;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.error.ErrorResponseWriter;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.Set;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.util.UrlPathHelper;

/**
 * specs/support-tools.md §2.4 rule 2. First filter of the application (before {@code RequestLoggingFilter} and the
 * security chain): {@code /internal/support/**} is served only on the support port, from loopback, with a loopback
 * {@code Host}; the support port serves nothing else. A refusal is the unknown-route {@code 404}, written here, so the
 * request never reaches security or a controller. {@code X-Forwarded-For} / {@code CF-Connecting-IP} are not read.
 */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
public class SupportPortGuardFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(SupportPortGuardFilter.class);
    static final String PREFIX = "/internal/support";
    private static final Set<String> LOOPBACK = Set.of("127.0.0.1", "::1", "0:0:0:0:0:0:0:1");

    private final SupportPort supportPort;
    private final ErrorResponseWriter errors;

    public SupportPortGuardFilter(SupportPort supportPort, ErrorResponseWriter errors) {
        this.supportPort = supportPort;
        this.errors = errors;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        boolean onSupportPort = supportPort.matches(request.getLocalPort());
        boolean supportPath = isSupportPath(request);
        if (!onSupportPort && !supportPath) {
            chain.doFilter(request, response);
            return;
        }
        String reason = !onSupportPort ? "wrong_port"
                : !supportPath ? "wrong_path"
                : !LOOPBACK.contains(request.getRemoteAddr()) ? "not_loopback"
                : !hostAllowed(request.getHeader(HttpHeaders.HOST)) ? "bad_host"
                : null;
        if (reason == null) {
            chain.doFilter(request, response);
            return;
        }
        log.warn("support_rejected reason={}", reason);
        errors.write(request, response, HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Resource not found");
    }

    private boolean hostAllowed(String host) {
        int port = supportPort.localPort();
        return host != null && (host.equals("127.0.0.1:" + port) || host.equals("localhost:" + port)
                || host.equals("[::1]:" + port));
    }

    /**
     * Raw URI and the decoded path without {@code ;params} and repeated slashes, so {@code /internal/%73upport/…} or
     * {@code /internal;x/support/…} on the API port is refused like the plain path (Spring MVC would match them).
     */
    static boolean isSupportPath(HttpServletRequest request) {
        String decoded = UrlPathHelper.defaultInstance.getPathWithinApplication(request).replaceAll("/{2,}", "/");
        return under(request.getRequestURI()) || under(decoded);
    }

    private static boolean under(String path) {
        return path != null && (path.equals(PREFIX) || path.startsWith(PREFIX + "/"));
    }
}
