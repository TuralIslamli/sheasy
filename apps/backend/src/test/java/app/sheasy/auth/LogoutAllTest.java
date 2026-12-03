package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static app.sheasy.auth.EmailCodeLimitsTest.assertRateLimited;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import io.micrometer.core.instrument.Counter;
import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-04: POST /v1/auth/logout-all. Access tokens issued before the call are older than the clock after advance(). */
@ExtendWith(OutputCaptureExtension.class)
class LogoutAllTest extends AuthIntegrationTest {

    @Autowired
    SessionService sessions;

    @Autowired
    AuthMetrics metrics;

    @Test
    void revokesEverySessionAndDeviceIncludingSupersededAndAllowsSignInAgain(CapturedOutput output) throws Exception {
        String email = newEmail();
        UUID user = createUserWithEmail(email);
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        SessionService.Tokens c = sessions.issue(user);
        for (int i = 0; i < 3; i++) {
            addDevice(user);
        }
        // Two rotations of C inside the grace: the first child is marked superseded (AUTH-01 rule 15).
        String superseded = json(refresh(c.refreshToken())).path("refreshToken").asText();
        clock.advance(Duration.ofSeconds(5));
        refresh(c.refreshToken());
        clock.advance(Duration.ofSeconds(2));

        MvcResult result = logoutAll(a.accessToken());

        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        assertThat(result.getResponse().getContentAsString()).isEmpty();
        var validAfter = jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", java.sql.Timestamp.class, user);
        for (SessionService.Tokens t : new SessionService.Tokens[] {a, b, c}) {
            assertError(refresh(t.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
            assertError(me(t.accessToken()), 401, "UNAUTHORIZED");
        }
        // Superseded token: plain 401, no second revocation (tokens_valid_after unchanged, no reuse log).
        clock.advance(Duration.ofSeconds(2));
        assertError(refresh(superseded), 401, "INVALID_REFRESH_TOKEN");
        assertThat(jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", java.sql.Timestamp.class, user))
                .isEqualTo(validAfter);
        assertThat(output.getOut()).doesNotContain("refresh_token_reuse");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user)).isZero();
        assertThat(redis.hasKey("rt:user:" + user)).isFalse();

        // Sign in again by email code.
        var session = signIn(email, "203.0.120.1");
        assertThat(session.path("isNewUser").asBoolean()).isFalse();
        assertThat(me(session.path("accessToken").asText()).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void anotherUserIsUntouched() throws Exception {
        UUID caller = createUserWithEmail(newEmail());
        UUID other = createUserWithEmail(newEmail());
        SessionService.Tokens mine = sessions.issue(caller);
        SessionService.Tokens theirs = sessions.issue(other);
        addDevice(other);
        clock.advance(Duration.ofSeconds(2));

        assertThat(logoutAll(mine.accessToken()).getResponse().getStatus()).isEqualTo(204);

        assertThat(me(theirs.accessToken()).getResponse().getStatus()).isEqualTo(200);
        assertThat(refresh(theirs.refreshToken()).getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, other)).isEqualTo(1);
    }

    @Test
    void withoutBearerOrWithTokenIssuedBeforeTokensValidAfterIsUnauthorized() throws Exception {
        assertError(mvc.perform(post("/v1/auth/logout-all")).andReturn(), 401, "UNAUTHORIZED");

        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens old = sessions.issue(user);
        clock.advance(Duration.ofSeconds(2));
        assertThat(logoutAll(old.accessToken()).getResponse().getStatus()).isEqualTo(204);

        assertError(logoutAll(old.accessToken()), 401, "UNAUTHORIZED");
    }

    @Test
    void sixthCallWithinAnHourIsRateLimited() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        for (int i = 0; i < 5; i++) {
            String token = sessions.issue(user).accessToken();
            clock.advance(Duration.ofSeconds(2));
            assertThat(logoutAll(token).getResponse().getStatus()).isEqualTo(204);
        }
        double before = limited();
        String token = sessions.issue(user).accessToken();
        clock.advance(Duration.ofSeconds(2));

        assertRateLimited(logoutAll(token), "RATE_LIMITED");

        assertThat(limited()).isEqualTo(before + 1);
    }

    @Test
    void logsCountsWithoutTokensOrEmail(CapturedOutput output) throws Exception {
        String email = newEmail();
        UUID user = createUserWithEmail(email);
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        addDevice(user);
        clock.advance(Duration.ofSeconds(2));

        logoutAll(a.accessToken());

        assertThat(output.getOut()).contains("sessions_revoked_all userId=" + user + " families=2 devices=1")
                .doesNotContain(a.accessToken()).doesNotContain(a.refreshToken()).doesNotContain(b.refreshToken())
                .doesNotContain(email);
    }

    private double limited() {
        Counter counter = metrics.registry().find(AuthMetrics.RATE_LIMITED).tag("reason", "logout_all").counter();
        return counter == null ? 0 : counter.count();
    }

    void addDevice(UUID user) {
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", UUID.randomUUID(), user,
                "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
    }

    MvcResult logoutAll(String accessToken) throws Exception {
        return mvc.perform(post("/v1/auth/logout-all").header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)).andReturn();
    }

    MvcResult me(String accessToken) throws Exception {
        return mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)).andReturn();
    }

    MvcResult refresh(String refreshToken) throws Exception {
        return mvc.perform(post("/v1/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}")).andReturn();
    }
}
