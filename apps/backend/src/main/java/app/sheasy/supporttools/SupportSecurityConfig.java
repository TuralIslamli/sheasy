package app.sheasy.supporttools;

import static org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher.pathPattern;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.error.ErrorResponseWriter;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpStatus;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;

/**
 * specs/support-tools.md §2.4 rule 3: own chain for requests of the support port, ordered before the API chain. No
 * JWT filter (a master token or {@code X-Internal-Key} means nothing here), no CORS, no session, no CSRF (no browser
 * client; {@link SupportPortGuardFilter} checks {@code Host}). Only {@code /internal/support/**} is served.
 */
@Configuration
public class SupportSecurityConfig {

    @Bean
    @Order(Ordered.HIGHEST_PRECEDENCE)
    SecurityFilterChain supportSecurity(HttpSecurity http, SupportPort supportPort, ErrorResponseWriter errorWriter)
            throws Exception {
        http
                .securityMatcher(request -> supportPort.matches(request.getLocalPort()))
                .csrf(AbstractHttpConfigurer::disable)
                .cors(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .requestCache(AbstractHttpConfigurer::disable)
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(pathPattern("/internal/support/**"), pathPattern("/error")).permitAll()
                        .anyRequest().denyAll())
                .exceptionHandling(exceptions -> exceptions
                        .authenticationEntryPoint((request, response, ex) -> errorWriter.write(request, response,
                                HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Resource not found"))
                        .accessDeniedHandler((request, response, ex) -> errorWriter.write(request, response,
                                HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Resource not found")));
        return http.build();
    }
}
