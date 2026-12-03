package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mockito;
import org.junit.jupiter.api.AfterEach;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-04 rule 4: Redis fails after commit (4 attempts) → 500; the database half stays; a repeated call finishes it. */
@ExtendWith(OutputCaptureExtension.class)
class LogoutAllRedisFailureTest extends AuthIntegrationTest {

    @Autowired
    SessionService sessions;

    /** Swaps Redis inside the shared SessionService bean for the test (no extra Spring context, as PublicBookingRedisFailureTest). */
    private void swapRedis(StringRedisTemplate template) {
        Object target = AopTestUtils.getTargetObject(sessions); // Object: otherwise javac picks setField(Class, ...)
        ReflectionTestUtils.setField(target, "redis", template);
    }

    @AfterEach
    void restoreRedis() {
        swapRedis(redis);
    }

    @Test
    void redisFailingFourTimesIsInternalErrorAndRepeatedCallCompletesTheRevocation(CapturedOutput output) throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", UUID.randomUUID(), user,
                "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
        clock.advance(Duration.ofSeconds(2));
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        swapRedis(down);

        assertError(logoutAll(a.accessToken()), 500, "INTERNAL_ERROR");

        Mockito.verify(down, Mockito.times(4)).opsForZSet();
        swapRedis(redis);
        assertThat(output.getOut()).contains("logout_all_revoke_failed userId=" + user);
        assertThat(jdbc.queryForObject("SELECT tokens_valid_after > now() - interval '1 minute' FROM users WHERE id = ?",
                Boolean.class, user)).isTrue();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user)).isZero();
        assertThat(redis.hasKey("rt:user:" + user)).isTrue();

        // Redis is back: the user signs in again (new session) and repeats the call.
        String fresh = sessions.issue(user).accessToken();
        assertThat(logoutAll(fresh).getResponse().getStatus()).isEqualTo(204);
        assertThat(redis.hasKey("rt:user:" + user)).isFalse();
        assertError(mvc.perform(post("/v1/auth/refresh").contentType("application/json")
                .content("{\"refreshToken\":\"" + b.refreshToken() + "\"}")).andReturn(), 401, "INVALID_REFRESH_TOKEN");
    }

    /** Leyla AUTH-04: Redis half failed, so old families are still in rt:user; refresh must check tokens_valid_after. */
    @Test
    void afterFailedRedisHalfOldRefreshTokensAreRejectedAndNewSessionKeepsWorking(CapturedOutput output) throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens thief = sessions.issue(user);
        SessionService.Tokens parent = sessions.issue(user);
        String child = json(refresh(parent.refreshToken())).path("refreshToken").asText();
        clock.advance(Duration.ofSeconds(31)); // past the grace: the parent becomes a reuse
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        swapRedis(down);

        assertError(logoutAll(thief.accessToken()), 500, "INTERNAL_ERROR");

        swapRedis(redis);
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(2);
        var validAfter = jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", java.sql.Timestamp.class, user);
        SessionService.Tokens fresh = sessions.issue(user); // the master signs in again after logout-all

        assertError(refresh(thief.refreshToken()), 401, "INVALID_REFRESH_TOKEN"); // would rotate
        // Old reuse (parent past the grace): plain 401 without revokeAll, so the new session survives.
        assertError(refresh(parent.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertError(refresh(child), 401, "INVALID_REFRESH_TOKEN");
        assertThat(output.getOut()).doesNotContain("refresh_token_reuse");
        assertThat(jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", java.sql.Timestamp.class, user))
                .isEqualTo(validAfter);
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(1); // old families dropped, only the new one

        assertThat(refresh(fresh.refreshToken()).getResponse().getStatus()).isEqualTo(200);
    }

    private MvcResult refresh(String refreshToken) throws Exception {
        return mvc.perform(post("/v1/auth/refresh").contentType("application/json")
                .content("{\"refreshToken\":\"" + refreshToken + "\"}")).andReturn();
    }

    private MvcResult logoutAll(String accessToken) throws Exception {
        return mvc.perform(post("/v1/auth/logout-all").header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)).andReturn();
    }
}
