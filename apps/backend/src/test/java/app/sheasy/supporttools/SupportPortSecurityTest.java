package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;

import app.sheasy.common.ratelimit.SlidingWindowCounter;
import app.sheasy.common.web.RequestLoggingFilter;
import java.net.InetAddress;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.security.autoconfigure.web.servlet.SecurityFilterProperties;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.core.annotation.Order;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.util.ReflectionTestUtils;

/** SUP-T0 acceptance criteria S-SEC-1…6, S-VAL-1/2, S-CORE-1/2 (specs/support-tools.md §9). */
class SupportPortSecurityTest extends SupportPortTestBase {

    @Autowired
    SupportPortGuardFilter guard;

    @Autowired
    SlidingWindowCounter counter;

    private Map<String, String> supportHeaders() {
        return Map.of("X-Support-Actor", "tural", "X-Support-Ticket", TICKET);
    }

    /** S-SEC-1. */
    @Test
    void searchOnApiPortIsNotFoundAndNotAudited(CapturedOutput output) {
        int before = allAuditRows();

        Http response = post(apiPort, "/internal/support/v1/accounts/search", supportHeaders(),
                "{\"mode\":\"slug\",\"slug\":\"usta-abc\"}");

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        assertThat(allAuditRows()).isEqualTo(before);
        assertThat(output.getOut()).contains("support_rejected reason=wrong_port");
    }

    /** S-SEC-1a: valid master JWT and support headers on the API port; guard runs first, nothing else does. */
    @ParameterizedTest
    @ValueSource(strings = {"/internal/support/v1/accounts/%s/delete", "/internal/support/v1/accounts/%s/revoke-sessions",
            "/internal/%%73upport/v1/accounts/%s/revoke-sessions", "/internal;x=1/support/v1/accounts/%s/revoke-sessions",
            "//internal//support/v1/accounts/%s/revoke-sessions"})
    void supportPathOnApiPortWithMasterJwtIsNotFoundBeforeAnyOtherFilter(String template, CapturedOutput output) {
        UUID user = createUser();
        String jwt = jwtService.issueAccessToken(user);
        Mockito.clearInvocations(jwtService);
        Object validAfter = jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", Object.class, user);
        Map<String, String> headers = new java.util.HashMap<>(supportHeaders());
        headers.put("Authorization", "Bearer " + jwt);

        Http response = post(apiPort, template.formatted(user), headers, "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        verify(supportSessions, never()).revoke(any(), any());
        verify(supportSessions, never()).preview(any(), any());
        verifyNoInteractions(jwtService); // the JWT filter did not run
        assertThat(jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", Object.class, user))
                .isEqualTo(validAfter);
        assertThat(auditRows(user)).isZero();
        // RequestLoggingFilter did not run: no access-log line for this request.
        assertThat(output.getOut().lines().filter(line -> line.contains("app.sheasy.access") && line.contains(user.toString())))
                .isEmpty();
    }

    @Test
    void guardIsOrderedBeforeRequestLoggingAndSecurity() {
        int guardOrder = SupportPortGuardFilter.class.getAnnotation(Order.class).value();
        assertThat(guardOrder).isLessThan(RequestLoggingFilter.class.getAnnotation(Order.class).value())
                .isLessThan(SecurityFilterProperties.DEFAULT_FILTER_ORDER);
    }

    /** S-SEC-1b. */
    @ParameterizedTest
    @ValueSource(strings = {"evil.example:%d", "127.0.0.1:8080", "127.0.0.1", "localhost", "LOCALHOST:%d"})
    void foreignHostOnSupportPortIsNotFound(String host, CapturedOutput output) {
        UUID user = createUser();
        Http response = post(port(), revokePath(user),
                Map.of("Host", host.formatted(port()), "X-Support-Actor", "tural", "X-Support-Ticket", TICKET),
                "{\"confirm\":false}");

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        assertThat(output.getOut()).contains("support_rejected reason=bad_host");
        assertThat(auditRows(user)).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"localhost:%d", "127.0.0.1:%d", "[::1]:%d"})
    void loopbackHostOnSupportPortIsServed(String host) {
        UUID user = createUser();
        Http response = post(port(), revokePath(user),
                Map.of("Host", host.formatted(port()), "X-Support-Actor", "tural", "X-Support-Ticket", TICKET),
                "{\"confirm\":false}");

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("preview").asBoolean()).isTrue();
    }

    /** §2.4 rule 2 (b): remote address must be loopback; X-Forwarded-For / CF-Connecting-IP are not read. */
    @Test
    void nonLoopbackRemoteIsNotFoundEvenWithForwardedHeaders(CapturedOutput output) throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", revokePath(UUID.randomUUID()));
        request.setLocalPort(port());
        request.setRemoteAddr("10.0.0.7");
        request.addHeader("Host", "127.0.0.1:" + port());
        request.addHeader("X-Forwarded-For", "127.0.0.1");
        request.addHeader("CF-Connecting-IP", "127.0.0.1");
        MockHttpServletResponse response = new MockHttpServletResponse();
        MockFilterChain chain = new MockFilterChain();

        guard.doFilter(request, response, chain);

        assertThat(response.getStatus()).isEqualTo(404);
        assertThat(chain.getRequest()).as("chain not called").isNull();
        assertThat(output.getOut()).contains("support_rejected reason=not_loopback");
    }

    /** S-SEC-1c on a support endpoint (the API side is in JsonInputConfigTest and below). */
    @Test
    void duplicateConfirmIsValidationErrorAndNothingRuns() {
        UUID user = createUser();
        addDevice(user);

        Http response = support(revokePath(user), "{\"confirm\":false,\"confirm\":true}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        verify(supportSessions, never()).revoke(any(), any());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user)).isEqualTo(1);
        assertThat(auditRows(user)).isZero();
    }

    @Test
    void duplicateKeyOnApiEndpointIsValidationError() {
        Http response = post(apiPort, "/v1/auth/refresh", Map.of(),
                "{\"refreshToken\":\"a\",\"refreshToken\":\"b\"}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
    }

    /** S-SEC-2. */
    @Test
    void supportConnectorIsBoundToLoopbackAndNeverPublished() throws Exception {
        Object address = supportPort.connector().getProperty("address");
        assertThat(address).isInstanceOf(InetAddress.class);
        assertThat(((InetAddress) address).getHostAddress()).isEqualTo("127.0.0.1");
        assertThat(port()).isPositive().isNotEqualTo(apiPort);

        Path root = Path.of("").toAbsolutePath().getParent().getParent();
        String dockerfile = Files.readString(root.resolve("docker/backend/Dockerfile"));
        assertThat(dockerfile.lines().filter(line -> line.startsWith("EXPOSE"))).containsExactly("EXPOSE 8080");
        try (Stream<Path> files = Files.list(root.resolve("infra"))) {
            for (Path compose : files.filter(f -> f.getFileName().toString().startsWith("docker-compose")).toList()) {
                assertThat(Files.readString(compose)).as(compose.toString()).doesNotContain("8081");
            }
        }
    }

    /** S-SEC-3. */
    @Test
    void internalKeyOrMasterJwtWithoutActorIsValidationError() {
        UUID user = createUser();
        Http response = post(port(), revokePath(user), Map.of("X-Internal-Key", "test-only-web-internal-key",
                "Authorization", "Bearer " + jwtService.issueAccessToken(user), "X-Support-Ticket", TICKET),
                "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        assertThat(response.fields()).containsExactly(Map.entry("actor", "required"));
        assertThat(auditRows(user)).isZero();
    }

    /** S-SEC-4. */
    @ParameterizedTest
    @ValueSource(strings = {"/v1/me", "/actuator/health", "/", "/v1/public/masters/usta-abc"})
    void otherPathsOnSupportPortAreNotFound(String path, CapturedOutput output) {
        Http response = raw(port(), "GET", path, Map.of("Host", "127.0.0.1:" + port(), "X-Support-Actor", "tural",
                "X-Support-Ticket", TICKET), null);

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        assertThat(output.getOut()).contains("support_rejected reason=wrong_path");
    }

    /** S-SEC-6. */
    @Test
    void logsHoldNoEmailPhoneOrBody(CapturedOutput output) {
        UUID user = createUser();
        support(revokePath(user), "{\"confirm\":false}");
        support(revokePath(user), "{\"confirm\":true}");
        support(revokePath(user), "{\"confirm\":\"+994501234567\"}");

        assertThat(output.getOut()).contains("support_action action=revoke_sessions actor=tural ticket=2027-001 userId=" + user)
                .doesNotContain(email(user)).doesNotContain("+994501234567").doesNotContain("\"confirm\"")
                .contains("support_rejected reason=body");
    }

    /** S-VAL-1. */
    @ParameterizedTest
    @ValueSource(strings = {"nobody:not_allowed", "Tural:invalid", "t:invalid", "tural ;x:invalid"})
    void actorNotAllowedOrInvalid(String actorAndCode, CapturedOutput output) {
        String[] parts = actorAndCode.split(":");
        UUID user = createUser();

        Http response = support(parts[0], revokePath(user), "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("actor", parts[1]));
        assertThat(auditRows(user)).isZero();
        assertThat(output.getOut()).contains("support_rejected reason=actor");
    }

    /** S-VAL-2. */
    @ParameterizedTest
    @ValueSource(strings = {":required", "2027-7:invalid", "abc:invalid", "2027-123456:invalid"})
    void ticketMissingOrInvalid(String ticketAndCode, CapturedOutput output) {
        String[] parts = ticketAndCode.split(":");
        UUID user = createUser();
        Map<String, String> headers = parts[0].isEmpty() ? Map.of("X-Support-Actor", "tural")
                : Map.of("X-Support-Actor", "tural", "X-Support-Ticket", parts[0]);

        Http response = post(port(), revokePath(user), headers, "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("ticket", parts[1]));
        assertThat(auditRows(user)).isZero();
        assertThat(output.getOut()).contains("support_rejected reason=ticket");
    }

    /** S-CORE-1. */
    @Test
    void sixtyFirstRequestOfOneActorIsRateLimitedOtherActorIsNot(CapturedOutput output) {
        UUID user = createUser();
        for (int i = 0; i < 60; i++) {
            assertThat(support(revokePath(user), "{\"confirm\":false}").status()).isEqualTo(200);
        }

        Http limited = support(revokePath(user), "{\"confirm\":false}");

        assertThat(limited.status()).isEqualTo(429);
        assertThat(limited.code()).isEqualTo("RATE_LIMITED");
        assertThat(Long.parseLong(limited.headers().get("retry-after"))).isPositive();
        assertThat(auditRows(user)).isEqualTo(60);
        assertThat(output.getOut()).contains("support_rejected reason=rate_limited");
        assertThat(support("rufat", revokePath(user), "{\"confirm\":false}").status()).isEqualTo(200);
    }

    /** S-SEC-1f (first half): 100 per rolling hour for all actors together. */
    @Test
    void hundredFirstRequestOfAllActorsIsRateLimited() {
        UUID user = createUser();
        for (int i = 0; i < 50; i++) {
            assertThat(support("tural", revokePath(user), "{\"confirm\":false}").status()).isEqualTo(200);
            assertThat(support("rufat", revokePath(user), "{\"confirm\":false}").status()).isEqualTo(200);
        }

        Http limited = support("rufat", revokePath(user), "{\"confirm\":false}");

        assertThat(limited.status()).isEqualTo(429);
        assertThat(limited.code()).isEqualTo("RATE_LIMITED");
        assertThat(auditRows(user)).isEqualTo(100);
    }

    /** S-CORE-2: fail closed. */
    @Test
    void redisDownIsInternalError() {
        UUID user = createUser();
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class, invocation -> {
            throw new RedisConnectionFailureException("down");
        });
        ReflectionTestUtils.setField(counter, "redis", down);
        try {
            Http response = support(revokePath(user), "{\"confirm\":true}");

            assertThat(response.status()).isEqualTo(500);
            assertThat(response.code()).isEqualTo("INTERNAL_ERROR");
            verify(supportSessions, never()).revoke(any(), any());
            assertThat(auditRows(user)).isZero();
        } finally {
            ReflectionTestUtils.setField(counter, "redis", redis);
        }
    }

    @Test
    void actorsComeFromConfiguration() {
        assertThat(new SupportProperties(true, 8081, List.of(" tural ", "", "rufat")).actors())
                .containsExactly("tural", "rufat");
    }
}
