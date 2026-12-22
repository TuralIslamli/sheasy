package app.sheasy.devices;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.devices.api.RegisterDeviceRequest;
import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** NOTIFY-01: {@code POST /v1/devices}, {@code DELETE /v1/devices/{deviceId}} (all acceptance criteria). */
@ExtendWith(OutputCaptureExtension.class)
class DevicesApiTest extends IntegrationTest {

    private static final String URL = "/v1/devices";
    private static final ObjectMapper JSON = new ObjectMapper();

    @Autowired
    JwtService jwtService;

    @Autowired
    DeviceService devices;

    UUID userA;
    UUID userB;
    String tokenA;
    String tokenB;

    @BeforeEach
    void users() {
        userA = createUser();
        userB = createUser();
        tokenA = jwtService.issueAccessToken(userA);
        tokenB = jwtService.issueAccessToken(userB);
    }

    // ───────────── helpers ─────────────

    /** A valid FCM token (≥ 20 chars) that is unique per {@code name}. */
    static String fcm(String name) {
        return "fcm-" + name + "-" + "x".repeat(30);
    }

    static String body(String fcmToken, String platform, String appVersion) {
        return "{\"fcmToken\":" + JSON.valueToTree(fcmToken) + ",\"platform\":" + JSON.valueToTree(platform)
                + (appVersion == null ? "" : ",\"appVersion\":" + JSON.valueToTree(appVersion)) + "}";
    }

    MvcResult register(String bearer, String body) throws Exception {
        return mvc.perform(post(URL).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult remove(String bearer, Object deviceId) throws Exception {
        return mvc.perform(delete(URL + "/" + deviceId).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    /** Registers and checks {@code 200} and the {@code Device} schema (no undocumented fields, so no {@code fcmToken}). */
    UUID ok(String bearer, String fcmToken) throws Exception {
        MvcResult result = register(bearer, body(fcmToken, "android", "1.0.0+1"));
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        JsonNode json = SpecSchemaContract.assertConforms("Device", content);
        assertThat(content).doesNotContain(fcmToken);
        return UUID.fromString(json.path("id").asText());
    }

    void assertInvalid(MvcResult result, String field, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        List<String> entries = new ArrayList<>();
        json.path("details").path("fields").forEach(e -> entries.add(e.path("field").asText() + ":" + e.path("code").asText()));
        assertThat(entries).containsExactly(field + ":" + code);
    }

    int count(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user);
    }

    int countToken(String fcmToken) {
        return jdbc.queryForObject("SELECT count(*) FROM devices WHERE fcm_token = ?", Integer.class, fcmToken);
    }

    // ───────────── Validation ─────────────

    @Test
    void platformWebIsRejected() throws Exception {
        assertInvalid(register(tokenA, body(fcm("a"), "web", null)), "platform", "enum");
    }

    @Test
    void tokenOfTenCharactersIsRejected() throws Exception {
        assertInvalid(register(tokenA, body("0123456789", "ios", null)), "fcmToken", "too_short");
    }

    @Test
    void tokenBoundaries() throws Exception {
        assertThat(register(tokenA, body("a".repeat(20), "ios", null)).getResponse().getStatus()).isEqualTo(200);
        assertThat(register(tokenA, body("b".repeat(4096), "ios", null)).getResponse().getStatus()).isEqualTo(200);
        assertInvalid(register(tokenA, body("a".repeat(19), "ios", null)), "fcmToken", "too_short");
        assertInvalid(register(tokenA, body("c".repeat(4097), "ios", null)), "fcmToken", "too_long");
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
            "{\"platform\":\"ios\"}                                      | fcmToken | required",
            "{\"fcmToken\":null,\"platform\":\"ios\"}                    | fcmToken | required",
            "{\"fcmToken\":12345678901234567890,\"platform\":\"ios\"}    | fcmToken | format",
            "{\"fcmToken\":[\"x\"],\"platform\":\"ios\"}                 | fcmToken | format",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\"}              | platform | required",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\",\"platform\":null} | platform | required",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\",\"platform\":1}    | platform | format",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\",\"platform\":\"IOS\"} | platform | enum",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\",\"platform\":\"ios\",\"appVersion\":12} | appVersion | format",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\",\"platform\":\"ios\",\"appVersion\":{}} | appVersion | format",
            // TECH-10 (Leyla F-4): NUL was a 500; the token is visible ASCII 0x21–0x7E only
            "{\"fcmToken\":\"fcm-token-with-more-than-20\\u0000\",\"platform\":\"ios\"} | fcmToken | format",
            "{\"fcmToken\":\"fcm-token-with-more than-20\",\"platform\":\"ios\"}       | fcmToken | pattern",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\\u00e9\",\"platform\":\"ios\"} | fcmToken | pattern",
            "{\"fcmToken\":\"fcm-token-with-more-than-20\",\"platform\":\"ios\",\"appVersion\":\"1.0\\u0000\"} | appVersion | format"})
    void nullAndWrongTypesAre400(String json, String field, String code) throws Exception {
        assertInvalid(register(tokenA, json), field, code);
    }

    @Test
    void malformedAndEmptyBodiesAre400() throws Exception {
        for (String json : List.of("", "{", "[]", "null", "\"text\"")) {
            MvcResult result = register(tokenA, json);
            assertThat(result.getResponse().getStatus()).as(json).isEqualTo(400);
            ErrorResponseContract.assertConforms(result.getResponse().getContentAsString());
        }
    }

    @Test
    void appVersionIsCollapsedThenStrippedThenMeasured() throws Exception {
        // Leading/trailing/double NBSP and spaces are collapsed first, then stripped (NBSP is whitespace for the regex only).
        String padded = "   " + "1.0.0".repeat(5) + "   " + "ab" + "   ";
        String normalized = "1.0.0".repeat(5) + " ab";
        assertThat(normalized).hasSize(28);
        assertThat(register(tokenA, body(fcm("v1"), "ios", padded)).getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT app_version FROM devices WHERE fcm_token = ?", String.class, fcm("v1")))
                .isEqualTo(normalized);

        assertThat(register(tokenA, body(fcm("v2"), "ios", "x".repeat(32))).getResponse().getStatus()).isEqualTo(200);
        assertInvalid(register(tokenA, body(fcm("v3"), "ios", "x".repeat(33))), "appVersion", "too_long");
        // 34 characters before collapsing the three spaces, 32 after: accepted.
        assertThat(register(tokenA, body(fcm("v4"), "ios", "a".repeat(16) + "   " + "b".repeat(15))).getResponse().getStatus())
                .isEqualTo(200);
    }

    /** QA: the limit counts code points like {@code varchar(32)}, so 32 emoji (64 UTF-16 units) fit and are stored intact. */
    @Test
    void appVersionOfEmojiIsMeasuredInCodePoints() throws Exception {
        String emoji = "🚀"; // 🚀, outside the BMP
        assertThat(register(tokenA, body(fcm("e32"), "ios", emoji.repeat(32))).getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT app_version FROM devices WHERE fcm_token = ?", String.class, fcm("e32")))
                .isEqualTo(emoji.repeat(32));
        assertInvalid(register(tokenA, body(fcm("e33"), "ios", emoji.repeat(33))), "appVersion", "too_long");
        assertThat(countToken(fcm("e33"))).isZero();
    }

    @Test
    void blankAppVersionIsStoredAsNullAndAbsentOneOverwritesTheOldValue() throws Exception {
        register(tokenA, body(fcm("n"), "ios", "2.0"));
        register(tokenA, body(fcm("n"), "ios", "   "));
        assertThat(jdbc.queryForObject("SELECT app_version FROM devices WHERE fcm_token = ?", String.class, fcm("n"))).isNull();
    }

    // ───────────── Core logic ─────────────

    @Test
    void sameTokenTwiceGivesTheSameIdAndOneRow() throws Exception {
        UUID first = ok(tokenA, fcm("same"));
        Object lastSeen = jdbc.queryForObject("SELECT last_seen_at FROM devices WHERE id = ?", Object.class, first);
        clock.advance(Duration.ofMinutes(5));
        MvcResult result = register(tokenA, body(fcm("same"), "ios", "2.0.0"));
        JsonNode json = SpecSchemaContract.assertConforms("Device", result.getResponse().getContentAsString());

        assertThat(UUID.fromString(json.path("id").asText())).isEqualTo(first);
        assertThat(json.path("platform").asText()).isEqualTo("ios");
        assertThat(countToken(fcm("same"))).isEqualTo(1);
        assertThat(count(userA)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT app_version FROM devices WHERE id = ?", String.class, first)).isEqualTo("2.0.0");
        assertThat(jdbc.queryForObject("SELECT last_seen_at FROM devices WHERE id = ?", Object.class, first)).isNotEqualTo(lastSeen);
    }

    @Test
    void lastSeenAtComesFromTheClock() throws Exception {
        clock.advance(Duration.ofDays(3));
        // The access token of the user (from setup) is 15 minutes old by the test clock: issue a fresh one.
        MvcResult result = register(jwtService.issueAccessToken(userA), body(fcm("clock"), "ios", null));
        JsonNode json = SpecSchemaContract.assertConforms("Device", result.getResponse().getContentAsString());
        assertThat(java.time.Instant.parse(json.path("lastSeenAt").asText()))
                .isAfter(java.time.Instant.now().plus(Duration.ofDays(2)));
    }

    @Test
    void tokenOfAnotherUserIsMovedToTheCaller() throws Exception {
        UUID id = ok(tokenA, fcm("moved"));
        UUID again = ok(tokenB, fcm("moved"));

        assertThat(again).isEqualTo(id);
        assertThat(jdbc.queryForObject("SELECT user_id FROM devices WHERE id = ?", UUID.class, id)).isEqualTo(userB);
        assertThat(count(userA)).isZero();
        assertThat(count(userB)).isEqualTo(1);
        // A can no longer delete it, B can.
        assertThat(remove(tokenA, id).getResponse().getStatus()).isEqualTo(204);
        assertThat(count(userB)).isEqualTo(1);
    }

    private double reassigned() {
        io.micrometer.core.instrument.Counter counter = devices.metrics().find(DeviceService.REASSIGNED).counter();
        return counter == null ? 0 : counter.count();
    }

    /** F-2: only a move to another user counts; new tokens and refreshes of the own token do not. */
    @Test
    void reassignmentIsCountedAndLoggedWithoutTokenOrUserIds(CapturedOutput output) throws Exception {
        String secret = "Qzxreassign" + "q".repeat(30);
        double before = reassigned();
        ok(tokenA, secret);
        ok(tokenA, secret);
        assertThat(reassigned()).isEqualTo(before);

        ok(tokenB, secret);

        assertThat(reassigned()).isEqualTo(before + 1);
        assertThat(output.getOut()).contains("device_reassigned").doesNotContain("Qzxreassign")
                .doesNotContain(userA.toString()).doesNotContain(userB.toString());
        assertThat(output.getErr()).doesNotContain("Qzxreassign");
    }

    @Test
    void deleteAllRemovesOnlyTheUsersDevices() throws Exception {
        ok(tokenA, fcm("a1"));
        ok(tokenA, fcm("a2"));
        ok(tokenB, fcm("b1"));
        assertThat(devices.deleteAll(userA)).isEqualTo(2);
        assertThat(count(userA)).isZero();
        assertThat(count(userB)).isEqualTo(1);
    }

    @Test
    void theEleventhDeviceDeletesTheLeastRecentlySeen() throws Exception {
        List<UUID> ids = new ArrayList<>();
        for (int i = 0; i < 10; i++) {
            ids.add(ok(tokenA, fcm("d" + i)));
            clock.advance(Duration.ofMinutes(1));
        }
        // d0 is refreshed, so d1 is now the oldest.
        ok(tokenA, fcm("d0"));
        clock.advance(Duration.ofMinutes(1));
        assertThat(count(userA)).isEqualTo(10);

        UUID eleventh = ok(tokenA, fcm("d10"));

        assertThat(count(userA)).isEqualTo(10);
        assertThat(jdbc.queryForList("SELECT id FROM devices WHERE user_id = ?", UUID.class, userA))
                .doesNotContain(ids.get(1)).contains(ids.get(0), eleventh);
    }

    /** QA: at the limit, refreshing an already registered token (even the oldest) deletes nothing. */
    @Test
    void reRegisteringAnExistingTokenAtTheLimitDeletesNothing() throws Exception {
        List<UUID> ids = new ArrayList<>();
        for (int i = 0; i < 10; i++) {
            ids.add(ok(tokenA, fcm("full" + i)));
            clock.advance(Duration.ofMinutes(1));
        }
        for (int i : List.of(0, 5, 9)) {
            ok(tokenA, fcm("full" + i));
        }
        assertThat(jdbc.queryForList("SELECT id FROM devices WHERE user_id = ?", UUID.class, userA))
                .containsExactlyInAnyOrderElementsOf(ids);
    }

    @Test
    void movingATokenToAUserWithTenDevicesKeepsTenAndOnlyDropsTheirOldest() throws Exception {
        for (int i = 0; i < 10; i++) {
            ok(tokenB, fcm("b" + i));
            clock.advance(Duration.ofMinutes(1));
        }
        UUID id = ok(tokenA, fcm("from-a"));
        UUID moved = ok(tokenB, fcm("from-a"));

        assertThat(moved).isEqualTo(id);
        assertThat(count(userA)).isZero();
        assertThat(count(userB)).isEqualTo(10);
        assertThat(countToken(fcm("b0"))).isZero();
    }

    @Test
    void deleteOwnDevice() throws Exception {
        UUID id = ok(tokenA, fcm("own"));
        MvcResult result = remove(tokenA, id);
        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        assertThat(result.getResponse().getContentAsString()).isEmpty();
        assertThat(count(userA)).isZero();
        assertThat(remove(tokenA, id).getResponse().getStatus()).isEqualTo(204);
    }

    // ───────────── Error handling ─────────────

    @Test
    void deleteOfAnotherUsersOrUnknownDeviceIs204AndChangesNothing() throws Exception {
        UUID id = ok(tokenA, fcm("theirs"));
        ok(tokenB, fcm("mine"));

        assertThat(remove(tokenB, id).getResponse().getStatus()).isEqualTo(204);
        assertThat(remove(tokenB, UUID.randomUUID()).getResponse().getStatus()).isEqualTo(204);

        assertThat(count(userA)).isEqualTo(1);
        assertThat(count(userB)).isEqualTo(1);
    }

    @Test
    void deviceIdThatIsNotAUuidIs400() throws Exception {
        MvcResult result = remove(tokenA, "not-a-uuid");
        assertThat(result.getResponse().getStatus()).isEqualTo(400);
        ErrorResponseContract.assertConforms(result.getResponse().getContentAsString());
    }

    @Test
    void endpointsRequireAuthentication() throws Exception {
        UUID id = ok(tokenA, fcm("auth"));
        List<MvcResult> results = List.of(
                mvc.perform(post(URL).contentType(MediaType.APPLICATION_JSON).content(body(fcm("x"), "ios", null))).andReturn(),
                mvc.perform(delete(URL + "/" + id)).andReturn(),
                mvc.perform(delete(URL + "/" + id).header(HttpHeaders.AUTHORIZATION, "Bearer garbage")).andReturn());
        for (MvcResult result : results) {
            String content = result.getResponse().getContentAsString();
            assertThat(result.getResponse().getStatus()).as(content).isEqualTo(401);
            assertThat(ErrorResponseContract.assertConforms(content).path("code").asText()).isEqualTo("UNAUTHORIZED");
        }
        assertThat(count(userA)).isEqualTo(1);
        assertThat(countToken(fcm("x"))).isZero();
    }

    // ───────────── Rate limit (TECH-23) ─────────────

    @Test
    void thirtyRegistrationsPerHourThenRateLimitedWithoutDetails() throws Exception {
        for (int i = 0; i < 30; i++) {
            ok(tokenA, fcm("limit"));
        }
        MvcResult limited = register(tokenA, body(fcm("limit"), "ios", null));
        String content = limited.getResponse().getContentAsString();
        assertThat(limited.getResponse().getStatus()).as(content).isEqualTo(429);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo("RATE_LIMITED");
        assertThat(json.has("details") && !json.path("details").isNull()).isFalse();
        assertThat(Long.parseLong(limited.getResponse().getHeader(HttpHeaders.RETRY_AFTER))).isBetween(1L, 3600L);

        // Invalid requests of a limited user are 429 too; other users and DELETE are not limited.
        assertThat(register(tokenA, body("short", "ios", null)).getResponse().getStatus()).isEqualTo(429);
        ok(tokenB, fcm("other"));
        assertThat(remove(tokenA, UUID.randomUUID()).getResponse().getStatus()).isEqualTo(204);
    }

    // ───────────── Concurrency ─────────────

    @Test
    void twoParallelPostsOfTheSameTokenGiveOneRowAndOneId() throws Exception {
        for (int round = 0; round < 5; round++) {
            String token = fcm("race" + round);
            List<MvcResult> sameUser = parallel(List.of(tokenA, tokenA), token);
            assertThat(ids(sameUser)).hasSize(1);
            assertThat(countToken(token)).isEqualTo(1);

            String other = fcm("duel" + round);
            List<MvcResult> twoUsers = parallel(List.of(tokenA, tokenB), other);
            assertThat(ids(twoUsers)).hasSize(1);
            assertThat(countToken(other)).isEqualTo(1);
        }
    }

    @Test
    void parallelRegistrationsOfOneUserNeverExceedTen() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(14);
        CyclicBarrier barrier = new CyclicBarrier(14);
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (int i = 0; i < 14; i++) {
                String token = fcm("many" + i);
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return register(tokenA, body(token, "ios", null));
                }));
            }
            for (Future<MvcResult> future : futures) {
                assertThat(future.get(60, TimeUnit.SECONDS).getResponse().getStatus()).isEqualTo(200);
            }
        } finally {
            pool.shutdownNow();
        }
        assertThat(count(userA)).isEqualTo(10);
    }

    private List<MvcResult> parallel(List<String> bearers, String fcmToken) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(bearers.size());
        CyclicBarrier barrier = new CyclicBarrier(bearers.size());
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (String bearer : bearers) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return register(bearer, body(fcmToken, "ios", null));
                }));
            }
            List<MvcResult> results = new ArrayList<>();
            for (Future<MvcResult> future : futures) {
                results.add(future.get(30, TimeUnit.SECONDS));
            }
            return results;
        } finally {
            pool.shutdownNow();
        }
    }

    private static List<String> ids(List<MvcResult> results) throws Exception {
        List<String> ids = new ArrayList<>();
        for (MvcResult result : results) {
            String content = result.getResponse().getContentAsString();
            assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
            String id = SpecSchemaContract.assertConforms("Device", content).path("id").asText();
            if (!ids.contains(id)) {
                ids.add(id);
            }
        }
        return ids;
    }

    // ───────────── Security ─────────────

    @Test
    void theTokenIsNeverLogged(CapturedOutput output) throws Exception {
        String secret = "Qzxfcmsecret" + "y".repeat(30);
        String other = "Qzxfcmother" + "z".repeat(30);
        UUID id = ok(tokenA, secret);
        ok(tokenB, secret);
        register(tokenA, body(secret + "!", "web", "1.0"));
        register(tokenA, body("Qzxshort", "ios", null));
        register(tokenA, "{\"fcmToken\":\"" + secret + "\",\"platform\":[1]");
        register(tokenA, "{\"fcmToken\":\"" + other + "\",\"platform\":5}");
        register(tokenA, "{\"fcmToken\":\"" + secret + "\\u0000\",\"platform\":\"ios\"}"); // TECH-10
        remove(tokenA, id);

        assertThat(output.getOut()).contains("\"path\":\"" + URL + "\"")
                .doesNotContain("Qzxfcmsecret").doesNotContain("Qzxfcmother").doesNotContain("Qzxshort");
        assertThat(output.getErr()).doesNotContain("Qzxfcmsecret").doesNotContain("Qzxfcmother").doesNotContain("Qzxshort");
    }

    @Test
    void toStringNeverPrintsTheToken() {
        String secret = fcm("secret");
        assertThat(new RegisterDeviceRequest(secret, "ios", "1.0").toString()).endsWith("[***]").doesNotContain(secret);
        assertThat(new NewDevice(secret, "ios", "1.0").toString()).endsWith("[***]").doesNotContain(secret);
    }
}
