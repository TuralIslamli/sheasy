package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-03 rule 13: Redis fails after commit → 500 after 4 attempts; the change stays and old refresh tokens are dead (D-83). */
@ExtendWith(OutputCaptureExtension.class)
class EmailChangeRedisFailureTest extends AuthIntegrationTest {

    @Autowired
    SessionService sessions;

    /** Swaps Redis inside the shared SessionService bean for the test (no extra Spring context). */
    private void swapRedis(StringRedisTemplate template) {
        Object target = AopTestUtils.getTargetObject(sessions); // Object: otherwise javac picks setField(Class, ...)
        ReflectionTestUtils.setField(target, "redis", template);
    }

    @AfterEach
    void restoreRedis() {
        swapRedis(redis);
    }

    @Test
    void redisFailingAfterCommitIsInternalErrorButTheChangeStaysAndOldRefreshTokensAreRejected(CapturedOutput output)
            throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        String c1 = start(a, fresh);
        String c2 = verifyCurrent(a, c1, lastCode(old));
        String code = lastCode(fresh);
        clock.advance(Duration.ofSeconds(2));
        // Reads work, deleting rt:user:{id} fails: requireActive passes, the revocation after commit does not.
        StringRedisTemplate spy = Mockito.spy(redis);
        Mockito.doThrow(new RedisConnectionFailureException("down")).when(spy).delete(Mockito.anyString());
        swapRedis(spy);

        MvcResult result = confirm(a, c2, code);

        assertError(result, 500, "INTERNAL_ERROR");
        Mockito.verify(spy, Mockito.times(4)).delete(Mockito.anyString());
        swapRedis(redis);
        assertThat(output.getOut()).contains("email_change_revoke_failed userId=" + user);
        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(fresh);
        // The families are still in Redis, but they are older than tokens_valid_after: refresh drops them (D-83).
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(2);
        assertError(refresh(b.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertError(refresh(a.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isZero();
        assertThat(signIn(fresh, "203.0.131.1").path("isNewUser").asBoolean()).isFalse();
    }

    private String start(SessionService.Tokens caller, String newEmail) throws Exception {
        MvcResult result = send("/v1/me/email/change", caller.accessToken(),
                "{\"newEmail\":\"" + newEmail + "\",\"locale\":\"az\"}");
        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(202);
        return json(result).path("challengeId").asText();
    }

    private String verifyCurrent(SessionService.Tokens caller, String challengeId, String code) throws Exception {
        MvcResult result = send("/v1/me/email/verify-current", caller.accessToken(),
                "{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code + "\"}");
        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(202);
        return json(result).path("challengeId").asText();
    }

    private MvcResult confirm(SessionService.Tokens caller, String challengeId, String code) throws Exception {
        return send("/v1/me/email/confirm", caller.accessToken(), "{\"challengeId\":\"" + challengeId + "\",\"code\":\""
                + code + "\",\"refreshToken\":\"" + caller.refreshToken() + "\"}");
    }

    private MvcResult refresh(String refreshToken) throws Exception {
        return mvc.perform(post("/v1/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}")).andReturn();
    }

    private MvcResult send(String path, String token, String content) throws Exception {
        return mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(content)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token).with(r -> {
                    r.setRemoteAddr("203.0.131.2");
                    return r;
                })).andReturn();
    }
}
