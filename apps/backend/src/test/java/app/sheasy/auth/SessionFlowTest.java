package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-01 rules 14–17: refresh rotation, 30 s grace, superseded pairs, reuse detection, max sessions, logout. */
class SessionFlowTest extends AuthIntegrationTest {

    @Autowired
    SessionService sessions;

    @Test
    void refreshRotatesAndLateReuseRevokesEverything() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens first = sessions.issue(user);
        SessionService.Tokens other = sessions.issue(user);

        MvcResult rotated = refresh(first.refreshToken());
        assertThat(rotated.getResponse().getStatus()).isEqualTo(200);
        JsonNode pair = json(rotated);
        assertThat(pair.path("refreshToken").asText()).isNotEqualTo(first.refreshToken());
        assertThat(pair.path("tokenType").asText()).isEqualTo("Bearer");
        assertThat(pair.path("expiresInSeconds").asInt()).isEqualTo(900);
        assertThat(pair.path("refreshExpiresInSeconds").asInt()).isEqualTo(2592000);

        clock.advance(Duration.ofSeconds(31));
        assertError(refresh(first.refreshToken()), 401, "INVALID_REFRESH_TOKEN");

        assertError(refresh(pair.path("refreshToken").asText()), 401, "INVALID_REFRESH_TOKEN");
        assertError(refresh(other.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(secure(first.accessToken())).isEqualTo(401);
        assertThat(secure(other.accessToken())).isEqualTo(401);
    }

    /** Security review NOTIFY-01 F-1: reuse of a refresh token also removes the push registrations. */
    @Test
    void refreshTokenReuseDeletesAllDevicesOfTheUserOnly() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        UUID bystander = createUserWithEmail(newEmail());
        SessionService.Tokens first = sessions.issue(user);
        sessions.issue(user);
        for (UUID owner : List.of(user, user, bystander)) {
            jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", UUID.randomUUID(), owner,
                    "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
        }
        assertThat(refresh(first.refreshToken()).getResponse().getStatus()).isEqualTo(200);
        clock.advance(Duration.ofSeconds(31));

        assertError(refresh(first.refreshToken()), 401, "INVALID_REFRESH_TOKEN");

        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user)).isZero();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, bystander)).isEqualTo(1);
    }

    @Test
    void retryInsideGraceGetsNewPairAndMarksThePreviousChildSuperseded() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens first = sessions.issue(user);
        SessionService.Tokens other = sessions.issue(user);

        JsonNode child = json(refresh(first.refreshToken()));
        clock.advance(Duration.ofSeconds(5));
        MvcResult retry = refresh(first.refreshToken());
        assertThat(retry.getResponse().getStatus()).isEqualTo(200);
        JsonNode second = json(retry);

        assertThat(redis.opsForHash().get("rt:" + sha256(child.path("refreshToken").asText()), "superseded"))
                .isEqualTo("true");
        assertThat(secure(other.accessToken())).isEqualTo(200);
        MvcResult otherRefresh = refresh(other.refreshToken());
        assertThat(otherRefresh.getResponse().getStatus()).isEqualTo(200);
        String otherAccess = json(otherRefresh).path("accessToken").asText();

        // The superseded child presented 60 s after the first rotation: reuse.
        clock.advance(Duration.ofSeconds(55));
        assertError(refresh(child.path("refreshToken").asText()), 401, "INVALID_REFRESH_TOKEN");
        assertError(refresh(second.path("refreshToken").asText()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(secure(second.path("accessToken").asText())).isEqualTo(401);
        assertThat(secure(otherAccess)).isEqualTo(401);
    }

    /** Security review AUTH-01 L-1: T0→T1→T1a inside the grace, then T0 again is reuse, not a second live branch. */
    @Test
    void retryOfParentWhoseChildWasAlreadyRotatedIsReuse() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens first = sessions.issue(user);
        SessionService.Tokens other = sessions.issue(user);

        JsonNode t1 = json(refresh(first.refreshToken()));
        clock.advance(Duration.ofSeconds(2));
        MvcResult t1aResult = refresh(t1.path("refreshToken").asText());
        assertThat(t1aResult.getResponse().getStatus()).isEqualTo(200);
        JsonNode t1a = json(t1aResult);

        clock.advance(Duration.ofSeconds(3));
        assertError(refresh(first.refreshToken()), 401, "INVALID_REFRESH_TOKEN");

        assertError(refresh(t1a.path("refreshToken").asText()), 401, "INVALID_REFRESH_TOKEN");
        assertError(refresh(other.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(secure(t1a.path("accessToken").asText())).isEqualTo(401);
        assertThat(secure(other.accessToken())).isEqualTo(401);
    }

    @Test
    void parallelRefreshesWithOneTokenStayInOneFamily() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens first = sessions.issue(user);

        ExecutorService pool = Executors.newFixedThreadPool(2);
        CyclicBarrier barrier = new CyclicBarrier(2);
        List<Future<MvcResult>> futures = new ArrayList<>();
        for (int i = 0; i < 2; i++) {
            futures.add(pool.submit(() -> {
                barrier.await(10, TimeUnit.SECONDS);
                return refresh(first.refreshToken());
            }));
        }
        List<String> tokens = new ArrayList<>();
        for (Future<MvcResult> future : futures) {
            MvcResult result = future.get(30, TimeUnit.SECONDS);
            assertThat(result.getResponse().getStatus()).isEqualTo(200);
            tokens.add(json(result).path("refreshToken").asText());
        }
        pool.shutdownNow();

        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(1L);
        long superseded = 0;
        for (String token : tokens) {
            if ("true".equals(redis.opsForHash().get("rt:" + sha256(token), "superseded"))) {
                superseded++;
            }
        }
        assertThat(superseded).isEqualTo(1);
    }

    @Test
    void eleventhSessionRevokesTheOldest() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        List<SessionService.Tokens> issued = new ArrayList<>();
        for (int i = 0; i < 11; i++) {
            issued.add(sessions.issue(user));
        }
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(10L);
        assertError(refresh(issued.get(0).refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(refresh(issued.get(1).refreshToken()).getResponse().getStatus()).isEqualTo(200);
        assertThat(refresh(issued.get(10).refreshToken()).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void eleventhSignInByEmailRevokesTheOldest() throws Exception {
        String email = newEmail();
        UUID user = createUserWithEmail(email);
        List<SessionService.Tokens> issued = new ArrayList<>();
        for (int i = 0; i < 10; i++) {
            issued.add(sessions.issue(user));
        }
        signIn(email, "203.0.117.1");
        assertError(refresh(issued.get(0).refreshToken()), 401, "INVALID_REFRESH_TOKEN");
    }

    @Test
    void logoutRevokesTheSessionAndDeletesTheDevice() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens tokens = sessions.issue(user);
        SessionService.Tokens other = sessions.issue(user);
        UUID device = UUID.randomUUID();
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", device, user,
                "fcm-" + device);

        MvcResult result = logout(tokens.accessToken(), "{\"refreshToken\":\"" + tokens.refreshToken() + "\",\"deviceId\":\""
                + device + "\"}");

        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        assertError(refresh(tokens.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE id = ?", Integer.class, device)).isZero();
        assertThat(refresh(other.refreshToken()).getResponse().getStatus()).isEqualTo(200);
        // Idempotent.
        assertThat(logout(tokens.accessToken(), "{\"refreshToken\":\"" + tokens.refreshToken() + "\"}")
                .getResponse().getStatus()).isEqualTo(204);
    }

    /** QA NOTIFY-01: logout without {@code deviceId} revokes the session but keeps every push registration. */
    @Test
    void logoutWithoutDeviceIdKeepsTheDevices() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens tokens = sessions.issue(user);
        for (int i = 0; i < 2; i++) {
            jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", UUID.randomUUID(), user,
                    "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
        }

        assertThat(logout(tokens.accessToken(), "{\"refreshToken\":\"" + tokens.refreshToken() + "\"}")
                .getResponse().getStatus()).isEqualTo(204);

        assertError(refresh(tokens.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user)).isEqualTo(2);
    }

    @Test
    void logoutDoesNotTouchAnotherUsersSessionOrDevice() throws Exception {
        UUID caller = createUserWithEmail(newEmail());
        UUID victim = createUserWithEmail(newEmail());
        SessionService.Tokens callerTokens = sessions.issue(caller);
        SessionService.Tokens victimTokens = sessions.issue(victim);
        UUID device = UUID.randomUUID();
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'android')", device, victim,
                "fcm-" + device);

        assertThat(logout(callerTokens.accessToken(), "{\"refreshToken\":\"" + victimTokens.refreshToken()
                + "\",\"deviceId\":\"" + device + "\"}").getResponse().getStatus()).isEqualTo(204);

        assertThat(refresh(victimTokens.refreshToken()).getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE id = ?", Integer.class, device)).isEqualTo(1);
    }

    @Test
    void logoutWithoutBearerIsUnauthorized() throws Exception {
        MvcResult result = mvc.perform(post("/v1/auth/logout").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"x\"}")).andReturn();
        assertError(result, 401, "UNAUTHORIZED");
    }

    @Test
    void unknownRefreshTokenIsInvalid() throws Exception {
        assertError(refresh("unknown-token"), 401, "INVALID_REFRESH_TOKEN");
    }

    /** Security review AUTH-01 I-5: a token longer than 64 chars is unknown without touching Redis. */
    @Test
    void overlongRefreshTokenIsInvalidAndLogoutStaysIdempotent() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens tokens = sessions.issue(user);
        assertThat(tokens.refreshToken()).hasSize(43).hasSizeLessThanOrEqualTo(SessionService.MAX_TOKEN_LENGTH);
        String overlong = "a".repeat(SessionService.MAX_TOKEN_LENGTH + 1);
        // Session keys only: the authenticated logout also counts in rl:api:{userId} (TECH-09).
        long keysBefore = redis.keys("rt:*").size();

        assertError(refresh(overlong), 401, "INVALID_REFRESH_TOKEN");
        assertThat(logout(tokens.accessToken(), "{\"refreshToken\":\"" + overlong + "\"}").getResponse().getStatus())
                .isEqualTo(204);

        assertThat(redis.keys("rt:*")).hasSize((int) keysBefore);
        assertThat(refresh(tokens.refreshToken()).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void refreshTokensAreStoredOnlyAsHashes() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        SessionService.Tokens tokens = sessions.issue(user);
        String rotated = json(refresh(tokens.refreshToken())).path("refreshToken").asText();

        for (String key : redis.keys("*")) {
            assertThat(key).doesNotContain(tokens.refreshToken()).doesNotContain(rotated);
            if (key.startsWith("rt:") && !key.startsWith("rt:user:")) {
                assertThat(key.substring(3)).matches("^[0-9a-f]{64}$");
                assertThat(redis.opsForHash().values(key).toString()).doesNotContain(tokens.refreshToken())
                        .doesNotContain(rotated);
            }
        }
        assertThat(redis.hasKey("rt:" + sha256(tokens.refreshToken()))).isTrue();
        assertThat(redis.hasKey("rt:" + sha256(rotated))).isTrue();
    }

    /** Every 200 answer is validated against AuthTokensResponse of the spec. */
    private MvcResult refresh(String refreshToken) throws Exception {
        MvcResult result = mvc.perform(post("/v1/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}")).andReturn();
        if (result.getResponse().getStatus() == 200) {
            SpecSchemaContract.assertConforms("AuthTokensResponse", body(result));
        }
        return result;
    }

    private MvcResult logout(String accessToken, String body) throws Exception {
        return mvc.perform(post("/v1/auth/logout").contentType(MediaType.APPLICATION_JSON).content(body)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)).andReturn();
    }

    private int secure(String accessToken) throws Exception {
        return mvc.perform(get("/v1/test/secure").header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken))
                .andReturn().getResponse().getStatus();
    }
}
