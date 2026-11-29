package app.sheasy.security;

import app.sheasy.user.UserRepository;
import io.jsonwebtoken.JwtException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.util.matcher.RequestMatcher;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Authenticates {@code Authorization: Bearer <jwt>} (AUTH-00 rule 3, D-48): valid RS256 signature with the configured
 * {@code kid}, not expired, user exists, {@code iat} not earlier than {@code users.tokens_valid_after} truncated to seconds
 * (release-1 §6.4: moved forward when refresh-token reuse is detected).
 * On any failure the request stays anonymous and protected routes answer {@code 401 UNAUTHORIZED}
 * through the entry point. Public routes are skipped (no DB lookup). Token values are never logged.
 * <p>
 * Not a Spring bean on purpose: as a bean it would also be registered as a plain servlet filter.
 */
class JwtAuthenticationFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(JwtAuthenticationFilter.class);
    private static final String BEARER = "Bearer ";

    private final JwtService jwtService;
    private final UserRepository userRepository;
    private final RequestMatcher publicRoutes;

    JwtAuthenticationFilter(JwtService jwtService, UserRepository userRepository, RequestMatcher publicRoutes) {
        this.jwtService = jwtService;
        this.userRepository = userRepository;
        this.publicRoutes = publicRoutes;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return publicRoutes.matches(request);
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header != null && header.regionMatches(true, 0, BEARER, 0, BEARER.length())) {
            authenticate(header.substring(BEARER.length()).trim()).ifPresent(user -> {
                SecurityContext context = SecurityContextHolder.createEmptyContext();
                context.setAuthentication(UsernamePasswordAuthenticationToken.authenticated(user, null, List.of()));
                SecurityContextHolder.setContext(context);
                // AUTH-00 rule 11: every authenticated response.
                response.setHeader(HttpHeaders.CACHE_CONTROL, "no-store");
            });
        }
        chain.doFilter(request, response);
    }

    private Optional<AuthenticatedUser> authenticate(String token) {
        JwtService.VerifiedToken verified;
        try {
            verified = jwtService.verify(token);
        } catch (JwtException | IllegalArgumentException e) {
            log.debug("Access token rejected: {}", e.getClass().getSimpleName());
            return Optional.empty();
        }
        Optional<Instant> tokensValidAfter = userRepository.findTokensValidAfterById(verified.userId());
        if (tokensValidAfter.isEmpty()) {
            log.debug("Access token rejected: user not found");
            return Optional.empty();
        }
        if (verified.issuedAt().isBefore(tokensValidAfter.get().truncatedTo(ChronoUnit.SECONDS))) {
            log.debug("Access token rejected: issued before tokens_valid_after");
            return Optional.empty();
        }
        return Optional.of(new AuthenticatedUser(verified.userId()));
    }
}
