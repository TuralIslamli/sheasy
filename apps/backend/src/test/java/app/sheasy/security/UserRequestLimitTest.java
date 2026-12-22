package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** TECH-09, release-1 §6.4 rule 9: 300 authenticated requests per user per minute, then 429 RATE_LIMITED without details. */
class UserRequestLimitTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Autowired
    StringRedisTemplate redis;

    UUID userA;
    String tokenA;
    String tokenB;

    @BeforeEach
    void users() {
        userA = createUser();
        createBusiness(userA);
        UUID userB = createUser();
        createBusiness(userB);
        tokenA = jwtService.issueAccessToken(userA);
        tokenB = jwtService.issueAccessToken(userB);
    }

    MvcResult getMe(String bearer) throws Exception {
        return mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    void assertLimited(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(429);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo("RATE_LIMITED");
        assertThat(json.has("details") && !json.path("details").isNull()).isFalse();
        assertThat(Long.parseLong(result.getResponse().getHeader(HttpHeaders.RETRY_AFTER))).isBetween(1L, 60L);
    }

    @Test
    void threeHundredRequestsPerMinuteThenRateLimited() throws Exception {
        for (int i = 0; i < UserRequestLimit.REQUESTS_PER_MINUTE; i++) {
            assertThat(getMe(tokenA).getResponse().getStatus()).as("request %d", i + 1).isEqualTo(200);
        }
        assertLimited(getMe(tokenA));
        assertThat(redis.getExpire("rl:api:" + userA)).isBetween(1L, 60L);

        // Invalid requests of a limited user are 429 before validation; another user is not limited.
        assertLimited(mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                .contentType(MediaType.APPLICATION_JSON).content("{}")).andReturn());
        assertThat(getMe(tokenB).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void requestsWithoutAValidTokenAreNotCounted() throws Exception {
        redis.opsForValue().set("rl:api:" + userA, "300", Duration.ofMinutes(1));
        assertThat(mvc.perform(get("/v1/me")).andReturn().getResponse().getStatus()).isEqualTo(401);
        // Public route with a valid token: the JWT filter skips it, so it is anonymous (its own IP limit may answer 429).
        mvc.perform(get("/v1/public/legal").header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)).andReturn();
        assertThat(redis.opsForValue().get("rl:api:" + userA)).isEqualTo("300");
        assertLimited(getMe(tokenA));
    }

    /** Idrak (QA): when the window ends (key expired) the user is served again and a new window of 60 s starts. */
    @Test
    void newWindowAfterTheOldOneEnds() throws Exception {
        String key = "rl:api:" + userA;
        redis.opsForValue().set(key, "300", Duration.ofMinutes(1));
        assertLimited(getMe(tokenA));
        redis.delete(key); // the window's end without waiting for real time
        assertThat(getMe(tokenA).getResponse().getStatus()).isEqualTo(200);
        assertThat(redis.opsForValue().get(key)).isEqualTo("1");
        assertThat(redis.getExpire(key)).isBetween(1L, 60L);
    }
}
