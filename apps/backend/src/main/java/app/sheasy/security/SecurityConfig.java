package app.sheasy.security;

import static org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher.pathPattern;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.error.ErrorResponseWriter;
import app.sheasy.config.SheasyProperties;
import app.sheasy.user.UserRepository;
import java.util.List;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.AnonymousAuthenticationFilter;
import org.springframework.security.web.header.HeaderWriterFilter;
import org.springframework.security.web.util.matcher.AnyRequestMatcher;
import org.springframework.security.web.util.matcher.OrRequestMatcher;
import org.springframework.security.web.util.matcher.RequestMatcher;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.DefaultCorsProcessor;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;
import org.springframework.web.filter.CorsFilter;

/**
 * Stateless API security (AUTH-00): JWT for everything except the public routes, ErrorResponse for 401,
 * CORS only on {@code /v1/public/**}, security headers.
 */
@Configuration
public class SecurityConfig {

    /**
     * Allow-list (TECH-01 review п.1): the auth operations with {@code security: []} in specs/api.openapi.yaml 0.4.0,
     * {@code /v1/public/**}, health, error and api-docs. Everything else under {@code /v1/auth/} (logout, any future
     * route, path variants such as {@code /v1/auth/logout/}) requires a token.
     */
    static final RequestMatcher PUBLIC_ROUTES = new OrRequestMatcher(
            pathPattern("/v1/auth/email/start"),
            pathPattern("/v1/auth/email/verify"),
            pathPattern("/v1/auth/google"),
            pathPattern("/v1/auth/apple"),
            pathPattern("/v1/auth/refresh"),
            pathPattern("/v1/public/**"),
            pathPattern("/actuator/health"),
            pathPattern("/actuator/health/**"),
            pathPattern("/error"),
            // springdoc output; enabled only in dev/test profiles (springdoc.api-docs.enabled).
            pathPattern("/v3/api-docs"),
            pathPattern("/v3/api-docs/**"));

    static final List<String> CORS_METHODS = List.of("GET", "POST", "OPTIONS");
    static final List<String> CORS_HEADERS = List.of("Content-Type", "Idempotency-Key", "X-Device-Id");

    @Bean
    SecurityFilterChain apiSecurity(HttpSecurity http, JwtService jwtService, UserRepository userRepository,
                                    ErrorResponseWriter errorWriter, SheasyProperties properties) throws Exception {
        http
                .csrf(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .requestCache(AbstractHttpConfigurer::disable)
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .cors(AbstractHttpConfigurer::disable)
                .addFilterAfter(publicCorsFilter(properties), HeaderWriterFilter.class)
                .headers(headers -> {
                    headers.contentTypeOptions(Customizer.withDefaults());
                    if (properties.hstsEnabled()) {
                        // TLS ends at the hosting proxy, so the request is not "secure" here: send HSTS on every response.
                        headers.httpStrictTransportSecurity(hsts -> hsts
                                .requestMatcher(AnyRequestMatcher.INSTANCE)
                                .maxAgeInSeconds(31_536_000)
                                .includeSubDomains(true));
                    } else {
                        headers.httpStrictTransportSecurity(hsts -> hsts.disable());
                    }
                })
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(PUBLIC_ROUTES).permitAll()
                        .anyRequest().authenticated())
                .exceptionHandling(exceptions -> exceptions
                        .authenticationEntryPoint((request, response, ex) -> {
                            response.setHeader(HttpHeaders.CACHE_CONTROL, "no-store");
                            errorWriter.write(request, response, HttpStatus.UNAUTHORIZED, ErrorCode.UNAUTHORIZED,
                                    "Authentication required");
                        }))
                .addFilterBefore(new JwtAuthenticationFilter(jwtService, userRepository, PUBLIC_ROUTES),
                        AnonymousAuthenticationFilter.class);
        return http.build();
    }

    /**
     * CORS for {@code /v1/public/**} only (AUTH-00 rule 6). Other paths get no CORS headers. A request from a
     * non-allowed origin gets {@code 403} without CORS headers and without a body.
     */
    static CorsFilter publicCorsFilter(SheasyProperties properties) {
        CorsConfiguration config = new CorsConfiguration();
        config.setAllowedOrigins(properties.cors().allowedOrigins());
        config.setAllowedMethods(CORS_METHODS);
        config.setAllowedHeaders(CORS_HEADERS);
        config.setAllowCredentials(false);
        config.setMaxAge(600L);
        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/v1/public/**", config);
        CorsFilter filter = new CorsFilter(source);
        filter.setCorsProcessor(new DefaultCorsProcessor() {
            @Override
            protected void rejectRequest(ServerHttpResponse response) {
                response.setStatusCode(HttpStatus.FORBIDDEN);
            }
        });
        return filter;
    }
}
