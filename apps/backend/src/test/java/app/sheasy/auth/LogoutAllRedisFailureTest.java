package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doCallRealMethod;
import static org.mockito.Mockito.doThrow;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mockito;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-04 rule 4: Redis fails after commit (4 attempts) → 500; the database half stays; a repeated call finishes it. */
@ExtendWith(OutputCaptureExtension.class)
class LogoutAllRedisFailureTest extends AuthIntegrationTest {

    @MockitoSpyBean
    SessionService sessions;

    @Test
    void redisFailingFourTimesIsInternalErrorAndRepeatedCallCompletesTheRevocation(CapturedOutput output) throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", UUID.randomUUID(), user,
                "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
        clock.advance(Duration.ofSeconds(2));
        var down = new IllegalStateException("redis down");
        doThrow(down).doThrow(down).doThrow(down).doThrow(down).doCallRealMethod().when(sessions).revokeAllInRedis(any());

        assertError(logoutAll(a.accessToken()), 500, "INTERNAL_ERROR");

        Mockito.verify(sessions, Mockito.times(4)).revokeAllInRedis(user);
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

    private MvcResult logoutAll(String accessToken) throws Exception {
        return mvc.perform(post("/v1/auth/logout-all").header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)).andReturn();
    }
}
