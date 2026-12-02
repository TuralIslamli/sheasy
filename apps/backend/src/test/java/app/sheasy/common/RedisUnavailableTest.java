package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.TestEndpoints;
import app.sheasy.support.TestInfra;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

/**
 * Leyla AUTH-00 review п.2 / Idrak: Redis that accepts TCP but never answers (hung). The rate limiter is fail-closed:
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
