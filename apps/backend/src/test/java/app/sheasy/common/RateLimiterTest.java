package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.common.ratelimit.RateLimiter;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import java.time.Duration;
import org.junit.jupiter.api.Test;
import java.util.concurrent.TimeUnit;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;

class RateLimiterTest extends IntegrationTest {

    @Autowired
    RateLimiter rateLimiter;

    @Autowired
    StringRedisTemplate redis;

    @Test
    void callAfterLimitIsRateLimitedWithRetryAfter() throws Exception {
        String key = uniqueKey();
        mvc.perform(get("/v1/public/test/rate-limited").param("key", key)).andExpect(status().isOk());
        mvc.perform(get("/v1/public/test/rate-limited").param("key", key)).andExpect(status().isOk());

        MvcResult limited = mvc.perform(get("/v1/public/test/rate-limited").param("key", key))
                .andExpect(status().isTooManyRequests()).andReturn();

        assertThat(ErrorResponseContract.assertConforms(limited.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("RATE_LIMITED");
        assertThat(Integer.parseInt(limited.getResponse().getHeader(HttpHeaders.RETRY_AFTER))).isBetween(1, 60);
    }

    @Test
    void windowStartsAtFirstHitAndExpires() throws Exception {
        String key = "test:" + uniqueKey();
        assertThat(rateLimiter.hit(key, 1, Duration.ofMillis(1500)).allowed()).isTrue();
        RateLimiter.Decision second = rateLimiter.hit(key, 1, Duration.ofMillis(1500));
        assertThat(second.allowed()).isFalse();
        assertThat(second.count()).isEqualTo(2);
        assertThat(second.retryAfterSeconds()).isBetween(1L, 2L);

        Thread.sleep(1700);
        assertThat(rateLimiter.hit(key, 1, Duration.ofMillis(1500)).allowed()).isTrue();
    }

    @Test
    void keysAreIndependent() {
        String a = "test:" + uniqueKey();
        String b = "test:" + uniqueKey();
        rateLimiter.hit(a, 1, Duration.ofSeconds(60));
        assertThat(rateLimiter.hit(a, 1, Duration.ofSeconds(60)).allowed()).isFalse();
        assertThat(rateLimiter.hit(b, 1, Duration.ofSeconds(60)).allowed()).isTrue();
    }

    /** TECH-51: a key that holds 0 (a hit of amount 0) keeps its window; the next hit must not restart it. */
    @Test
    void aKeyHoldingZeroKeepsItsWindow() {
        String key = "test:" + uniqueKey();
        rateLimiter.hit(key, 0, 10, Duration.ofSeconds(60));
        RateLimiter.Decision next = rateLimiter.hit(key, 5, 10, Duration.ofHours(1));

        assertThat(next.count()).isEqualTo(5);
        assertThat(redis.getExpire(key, TimeUnit.MILLISECONDS)).isBetween(1L, 60_000L);
    }
}
