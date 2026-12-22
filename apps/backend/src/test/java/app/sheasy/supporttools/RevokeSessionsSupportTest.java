package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.AuthRateLimitService;
import app.sheasy.auth.SessionService;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.sql.Timestamp;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;

/** SUP-T2 {@code revoke-sessions} (specs/support-tools.md §3.2), AC T2-1…T2-7, plus the whole path through the script. */
class RevokeSessionsSupportTest extends SupportPortTestBase {

    @Autowired
    SessionService sessions;

    @Autowired
    AuthRateLimitService rateLimits;

    private void swapSessionRedis(StringRedisTemplate template) {
        Object target = AopTestUtils.getTargetObject(sessions); // Object: otherwise javac picks setField(Class, ...)
        ReflectionTestUtils.setField(target, "redis", template);
    }

    @AfterEach
    void restoreRedis() {
        swapSessionRedis(redis);
    }

    private Timestamp validAfter(UUID user) {
        return jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", Timestamp.class, user);
    }

    private int devices(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user);
    }

    private String outcome(UUID user) {
        return jdbc.queryForObject("SELECT outcome FROM support_actions WHERE user_id = ? ORDER BY at DESC LIMIT 1",
                String.class, user);
    }

    private Http me(String accessToken) {
        return raw(apiPort, "GET", "/v1/me", Map.of("Host", "127.0.0.1:" + apiPort, "Authorization", "Bearer " + accessToken),
                null);
    }

    private Http refresh(String refreshToken) {
        return post(apiPort, "/v1/auth/refresh", Map.of(), "{\"refreshToken\":\"" + refreshToken + "\"}");
    }

    /** T2-1. */
    @ParameterizedTest
    @ValueSource(strings = {"{\"confirm\":false}", "{}"})
    void previewCountsAndChangesNothing(String body) {
        UUID user = createUser();
        sessions.issue(user);
        sessions.issue(user);
        addDevice(user);
        Timestamp before = validAfter(user);

        Http response = support(revokePath(user), body);

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("userId").asText()).isEqualTo(user.toString());
        assertThat(response.json().path("preview").asBoolean()).isTrue();
        assertThat(response.json().path("activeFamilies").asInt()).isEqualTo(2);
        assertThat(response.json().path("devices").asInt()).isEqualTo(1);
        assertThat(validAfter(user)).isEqualTo(before);
        assertThat(devices(user)).isEqualTo(1);
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(2);
        assertThat(outcome(user)).isEqualTo("preview");
        assertThat(jdbc.queryForMap("SELECT actor, action, ticket_no FROM support_actions WHERE user_id = ?", user))
                .containsExactlyInAnyOrderEntriesOf(Map.of("actor", "tural", "action", "revoke_sessions", "ticket_no", TICKET));
    }

    /** T2-2 and T2-3. */
    @Test
    void confirmRevokesEverythingAndOldTokensStopWorking(CapturedOutput output) {
        UUID user = createMaster();
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        addDevice(user);
        addDevice(user);
        assertThat(me(a.accessToken()).status()).isEqualTo(200);
        clock.advance(Duration.ofSeconds(2));

        Http response = support(revokePath(user), "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("preview").asBoolean()).isFalse();
        assertThat(response.json().path("devicesDeleted").asInt()).isEqualTo(2);
        assertThat(response.json().path("familiesRevoked").asInt()).isEqualTo(2);
        assertThat(response.json().path("redisCleanup").asText()).isEqualTo("ok");
        assertThat(response.json().path("tokensValidAfter").asText())
                .endsWith("Z").isEqualTo(validAfter(user).toInstant().toString());
        assertThat(validAfter(user).toInstant()).isCloseTo(clock.instant(), org.assertj.core.api.Assertions.within(
                5, java.time.temporal.ChronoUnit.SECONDS));
        assertThat(devices(user)).isZero();
        assertThat(redis.hasKey("rt:user:" + user)).isFalse();
        assertThat(outcome(user)).isEqualTo("ok");
        assertThat(output.getOut()).contains("support_action action=revoke_sessions actor=tural ticket=2027-001 userId="
                + user + " outcome=ok");

        for (SessionService.Tokens t : List.of(a, b)) {
            assertThat(me(t.accessToken()).status()).isEqualTo(401);
            Http refreshed = refresh(t.refreshToken());
            assertThat(refreshed.status()).isEqualTo(401);
            assertThat(refreshed.code()).isEqualTo("INVALID_REFRESH_TOKEN");
        }
    }

    /** T2-4. */
    @Test
    void redisFailingAfterCommitIsReportedNotThrown(CapturedOutput output) {
        UUID user = createMaster();
        SessionService.Tokens a = sessions.issue(user);
        addDevice(user);
        clock.advance(Duration.ofSeconds(2));
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        swapSessionRedis(down);

        Http response = support(revokePath(user), "{\"confirm\":true}");

        Mockito.verify(down, Mockito.times(4)).opsForZSet();
        swapSessionRedis(redis);
        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("redisCleanup").asText()).isEqualTo("failed");
        assertThat(devices(user)).isZero();
        assertThat(outcome(user)).isEqualTo("ok");
        assertThat(output.getOut()).contains("support_revoke_redis_failed userId=" + user);
        assertThat(redis.hasKey("rt:user:" + user)).isTrue();
        assertThat(me(a.accessToken()).status()).isEqualTo(401);
        assertThat(refresh(a.refreshToken()).code()).isEqualTo("INVALID_REFRESH_TOKEN");
    }

    /** §3.2 rule 4 (Idrak): after a Redis failure, repeating the command finishes the cleanup. */
    @Test
    void repeatAfterRedisFailureFinishesTheCleanup() {
        UUID user = createMaster();
        sessions.issue(user);
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        swapSessionRedis(down);
        assertThat(support(revokePath(user), "{\"confirm\":true}").json().path("redisCleanup").asText())
                .isEqualTo("failed");
        swapSessionRedis(redis);
        assertThat(redis.hasKey("rt:user:" + user)).isTrue();

        Http again = support(revokePath(user), "{\"confirm\":true}");

        assertThat(again.status()).isEqualTo(200);
        assertThat(again.json().path("redisCleanup").asText()).isEqualTo("ok");
        assertThat(again.json().path("familiesRevoked").asInt()).isEqualTo(1);
        assertThat(redis.hasKey("rt:user:" + user)).isFalse();
        assertThat(jdbc.queryForList("SELECT outcome FROM support_actions WHERE user_id = ?", String.class, user))
                .containsExactly("ok", "ok");
    }

    /** §2.4 rule 8 (Idrak): one account per call — sessions, devices and tokens of another user stay. */
    @Test
    void otherUsersSessionsAreUntouched() {
        UUID target = createMaster();
        UUID other = createMaster();
        sessions.issue(target);
        SessionService.Tokens kept = sessions.issue(other);
        addDevice(other);
        Timestamp otherValidAfter = validAfter(other);
        clock.advance(Duration.ofSeconds(2));

        assertThat(support(revokePath(target), "{\"confirm\":true}").status()).isEqualTo(200);

        assertThat(validAfter(other)).isEqualTo(otherValidAfter);
        assertThat(devices(other)).isEqualTo(1);
        assertThat(redis.opsForZSet().zCard("rt:user:" + other)).isEqualTo(1);
        assertThat(me(kept.accessToken()).status()).isEqualTo(200);
        assertThat(auditRows(other)).isZero();
    }

    /** T2-1 boundary (Idrak): an account without sessions or devices previews zeros. */
    @Test
    void previewOfAccountWithoutSessionsIsZeros() {
        UUID user = createUser();

        Http response = support(revokePath(user), "{\"confirm\":false}");

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("activeFamilies").asInt()).isZero();
        assertThat(response.json().path("devices").asInt()).isZero();
    }

    /** §2.4 rule 5 / §5.3 rule 4 (Idrak): no body, or JSON null, is 400 and leaves no audit row and no change. */
    @ParameterizedTest
    @ValueSource(strings = {"", "null", "[]"})
    void missingOrNonObjectBodyIsValidationErrorWithoutAudit(String body) {
        UUID user = createUser();
        addDevice(user);

        Http response = support(revokePath(user), body);

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        assertThat(devices(user)).isEqualTo(1);
        assertThat(auditRows(user)).isZero();
    }

    /** T2-5. */
    @Test
    void mastersOwnLogoutAllLimitIsNeitherCheckedNorConsumed() {
        UUID user = createUser();
        String key = "logoutall:user:" + user;
        for (int i = 0; i < 5; i++) {
            rateLimits.record(key, Duration.ofMinutes(60));
        }

        Http response = support(revokePath(user), "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(200);
        assertThat(redis.opsForZSet().zCard(key)).isEqualTo(5);
    }

    /** T2-6. */
    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void unknownUserIsNotFoundAndAudited(boolean confirm) {
        UUID unknown = UUID.randomUUID();

        Http response = support(revokePath(unknown), "{\"confirm\":" + confirm + "}");

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        assertThat(outcome(unknown)).isEqualTo("NOT_FOUND");
    }

    /** T2-7 and §2.4 rule 8 (UUIDv4, lower case). */
    @ParameterizedTest
    @ValueSource(strings = {"not-a-uuid", "1-1-1-1-1", "3F0C6A52-1B2C-4D3E-8F40-123456789ABC",
            "3f0c6a52-1b2c-1d3e-8f40-123456789abc"})
    void userIdThatIsNotAUuidV4IsValidationError(String userId, CapturedOutput output) {
        int before = allAuditRows();

        Http response = support("/internal/support/v1/accounts/" + userId + "/revoke-sessions", "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        assertThat(response.fields()).containsOnlyKeys("userId");
        assertThat(allAuditRows()).isEqualTo(before);
        assertThat(output.getOut()).contains("support_rejected reason=body");
    }

    /** §2.4 rule 5: JSON only. */
    @Test
    void nonJsonBodyIsValidationErrorWithoutAudit() {
        UUID user = createUser();
        Http response = post(port(), revokePath(user), Map.of("Content-Type", "text/plain", "X-Support-Actor", "tural",
                "X-Support-Ticket", TICKET), "confirm=true");

        assertThat(response.status()).isEqualTo(400);
        assertThat(auditRows(user)).isZero();
    }

    /** The whole path: script in the image → curl → support port → command → audit (S-CORE-3, T2-2). */
    @Test
    void scriptRunsTheCommandEndToEnd() throws Exception {
        UUID user = createUser();
        sessions.issue(user);
        addDevice(user);

        Script preview = runScript("revoke-sessions", "--actor", "tural", "--ticket", "2027-002", "--user", user.toString());
        assertThat(preview.exit()).isZero();
        assertThat(preview.out()).contains("\"preview\":true").contains("PREVIEW — nothing changed").endsWith("OK\n");
        assertThat(devices(user)).isEqualTo(1);

        Script done = runScript("revoke-sessions", "--actor", "tural", "--ticket", "2027-002", "--user", user.toString(),
                "--confirm");
        assertThat(done.exit()).isZero();
        assertThat(done.out()).contains("\"devicesDeleted\":1").doesNotContain("PREVIEW").endsWith("OK\n");
        assertThat(devices(user)).isZero();
        assertThat(jdbc.queryForList("SELECT outcome FROM support_actions WHERE user_id = ? AND ticket_no = '2027-002' "
                + "ORDER BY at", String.class, user)).containsExactly("preview", "ok");

        Script refused = runScript("revoke-sessions", "--actor", "nobody", "--ticket", "2027-002", "--user", user.toString());
        assertThat(refused.exit()).isEqualTo(1);
        assertThat(refused.out()).endsWith("ERROR VALIDATION_ERROR\n");
    }

    record Script(int exit, String out) {
    }

    private Script runScript(String... args) throws IOException, InterruptedException {
        List<String> command = new java.util.ArrayList<>(List.of("bash", SupportScriptTest.SCRIPT.toString()));
        command.addAll(List.of(args));
        ProcessBuilder builder = new ProcessBuilder(command).redirectInput(ProcessBuilder.Redirect.from(
                Path.of("/dev/null").toFile()));
        builder.environment().put("SUPPORT_PORT", Integer.toString(port()));
        Process process = builder.start();
        assertThat(process.waitFor(30, TimeUnit.SECONDS)).isTrue();
        return new Script(process.exitValue(), new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8));
    }
}
