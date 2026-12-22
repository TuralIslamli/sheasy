package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.TestEndpoints;
import app.sheasy.support.TestInfra;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.util.UUID;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Leyla AUTH-00 review п.2 / Idrak: Redis that accepts TCP but never answers (hung). The rate limiter is fail-closed
 * (except the per-user request limit of TECH-09, which fails open):
 * the request ends with {@code 500 INTERNAL_ERROR} per ErrorResponse within the 2 s timeout, not after Lettuce's 60 s.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestEndpoints.class)
class RedisUnavailableTest {

    /** Kernel completes the TCP handshake (backlog), nothing ever reads or answers. */
    private static final ServerSocket HUNG_REDIS = hungServer();

    @Autowired
    MockMvc mvc;

    @Autowired
    JdbcTemplate jdbc;

    @Autowired
    TransactionTemplate transactions;

    @Autowired
    JwtService jwtService;

    @DynamicPropertySource
    static void infra(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", TestInfra::dbUrl);
        registry.add("spring.datasource.username", TestInfra::dbUser);
        registry.add("spring.datasource.password", TestInfra::dbPassword);
        registry.add("spring.data.redis.url", () -> "redis://127.0.0.1:" + HUNG_REDIS.getLocalPort());
    }

    @AfterAll
    static void close() throws IOException {
        HUNG_REDIS.close();
    }

    @Test
    void rateLimitedRouteFailsFastWithInternalError() throws Exception {
        long started = System.nanoTime();
        MvcResult result = mvc.perform(get("/v1/public/test/rate-limited").param("key", "redis-down"))
                .andExpect(status().isInternalServerError()).andReturn();
        long elapsedMillis = (System.nanoTime() - started) / 1_000_000;

        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("INTERNAL_ERROR");
        assertThat(elapsedMillis).as("fails within the configured timeouts, not Lettuce's 60 s default").isLessThan(10_000);
    }

    /** TECH-09 F-1: the per-user request limit fails open, so an authenticated route without its own limit still works. */
    @Test
    void authenticatedRouteWorksBecauseThePerUserLimitFailsOpen() throws Exception {
        UUID user = UUID.randomUUID();
        UUID business = UUID.randomUUID();
        String slug = "usta-" + business.toString().substring(0, 8);
        transactions.executeWithoutResult(tx -> {
            jdbc.update("INSERT INTO users (id, email, email_verified_at, tokens_valid_after, terms_accepted_at, terms_version, "
                    + "privacy_policy_version) VALUES (?, ?, now(), now() - interval '1 hour', now(), '2026-12-01', '2026-12-01')",
                    user, "u" + user.toString().replace("-", "") + "@example.com");
            jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'random')", slug, business);
            jdbc.update("INSERT INTO businesses (id, slug) VALUES (?, ?)", business, slug);
            jdbc.update("INSERT INTO business_members (business_id, user_id, role) VALUES (?, ?, 'owner')", business, user);
        });
        mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(user)))
                .andExpect(status().isOk());
    }

    @Test
    void routesWithoutRedisKeepWorking() throws Exception {
        // The public master routes are rate-limited (BOOKING-01), so they fail closed like the probe above.
        mvc.perform(get("/v1/public/nothing")).andExpect(status().isNotFound());
    }

    private static ServerSocket hungServer() {
        try {
            return new ServerSocket(0, 50, InetAddress.getLoopbackAddress());
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
