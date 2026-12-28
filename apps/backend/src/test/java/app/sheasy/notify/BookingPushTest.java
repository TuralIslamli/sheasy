package app.sheasy.notify;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.booking.BookingCreated;
import app.sheasy.config.TimeConfig;
import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.TestFcmCredentials;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentLinkedDeque;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.Executors;
import java.util.concurrent.ThreadLocalRandom;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.springframework.http.MediaType;
import org.springframework.scheduling.config.ScheduledTask;
import org.springframework.scheduling.config.ScheduledTaskHolder;
import org.springframework.scheduling.config.Task;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MvcResult;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * NOTIFY-02 AC. The shared context's notifier gets an {@link FcmPushSender} that talks to a local FCM + OAuth stub (no
 * call leaves the machine) and short retry delays; both are restored after each test, so no extra Spring context is
 * started. The clock reads Monday 2026-11-30 12:00 Baku. Every test uses its own master and tokens, so leftovers of
 * other tests never count.
 */
@ExtendWith(OutputCaptureExtension.class)
class BookingPushTest extends IntegrationTest {

    private static final ObjectMapper JSON = JsonMapper.builder().build();
    private static final String OK = "{\"name\":\"projects/sheasy-test/messages/1\"}";
    private static final Deque<String[]> ANSWERS = new ConcurrentLinkedDeque<>(); // {status, body}, then 200 OK
    private static final List<Call> SENDS = new CopyOnWriteArrayList<>();
    private static final AtomicInteger TOKEN_CALLS = new AtomicInteger();
    private static final AtomicInteger TOKEN_STATUS = new AtomicInteger(200);
    private static final AtomicLong SEND_DELAY_MILLIS = new AtomicLong();
    private static final HttpServer FCM = start();
    private static final String NOTES = "Qzxnotesmarker";
    private static final String PHONE = "+994557771234";

    @Autowired
    BookingPushNotifier notifier;

    @Autowired
    PushSender configuredSender;

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    ApplicationEventPublisher events;

    @Autowired
    ObjectMapper mapper;

    @Autowired
    JwtService jwtService;

    @Autowired
    ScheduledTaskHolder scheduled;

    record Call(String authorization, JsonNode message) {
    }

    record Master(UUID business, UUID owner, UUID service) {
    }

    @BeforeEach
    void fcmStub() {
        clock.startAt(baku("2026-11-30T12:00"));
        String base = "http://127.0.0.1:" + FCM.getAddress().getPort();
        ReflectionTestUtils.setField(notifier, "sender",
                new FcmPushSender(TestFcmCredentials.json(), URI.create(base + "/token"), URI.create(base), mapper, clock));
        ReflectionTestUtils.setField(notifier, "retryDelays", List.of(Duration.ofMillis(50), Duration.ofMillis(100), Duration.ofMillis(150)));
        ANSWERS.clear();
        SENDS.clear();
        TOKEN_CALLS.set(0);
        TOKEN_STATUS.set(200);
        SEND_DELAY_MILLIS.set(0);
    }

    @AfterEach
    void restore() {
        ReflectionTestUtils.setField(notifier, "sender", configuredSender);
        ReflectionTestUtils.setField(notifier, "retryDelays", BookingPushNotifier.RETRY_DELAYS);
        ReflectionTestUtils.setField(notifier, "redis", redis);
    }

    // ───────────── core logic ─────────────

    @Test
    void onlineBookingPushesAzTextAfterTheResponseAndLogsNoPii(CapturedOutput output) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        SEND_DELAY_MILLIS.set(2_000); // FCM is slow: the booking answer must not wait for it

        long started = System.nanoTime();
        MvcResult result = book(m, "2026-12-01T14:30", "Aysel");
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(201);
        assertThat((System.nanoTime() - started) / 1_000_000).isLessThan(1_500);

        JsonNode message = await(1, token).get(0).message();
        assertThat(message.path("notification").path("title").asString()).isEqualTo("Yeni online qeyd");
        assertThat(message.path("notification").path("body").asString()).isEqualTo("Aysel · Manikür + Örtük · sabah, 14:30");
        awaitLog(output, "push_sent");
        assertThat(output.getAll()).doesNotContain(token).doesNotContain("Aysel").doesNotContain("Manikür + Örtük")
                .doesNotContain("sabah, 14:30").doesNotContain("ya29.");
    }

    @Test
    void ruLocaleOnAnotherDayShowsDayAndMonth() throws Exception {
        Master m = master("ru");
        String token = device(m.owner());
        publish(m, appointment(m, "2026-12-02T14:30", "Aysel"));

        JsonNode message = await(1, token).get(0).message();
        assertThat(message.path("notification").path("body").asString()).endsWith("2 декабря, 14:30");
        assertThat(message.path("notification").path("title").asString()).isEqualTo("Новая онлайн-запись");
    }

    @Test
    void everyDeviceOfTheOwnerGetsOneMessage() throws Exception {
        Master m = master("en");
        String first = device(m.owner());
        String second = device(m.owner());
        publish(m, appointment(m, "2026-11-30T16:00", "Aysel"));

        List<Call> calls = await(2, first, second);
        assertThat(calls).extracting(call -> call.message().path("token").asString()).containsExactlyInAnyOrder(first, second);
        assertThat(calls.get(0).message().path("notification").path("body").asString()).isEqualTo("Aysel · Manikür + Örtük · today, 16:00");
        assertThat(calls.get(0).authorization()).isEqualTo("Bearer ya29.test-access");
        assertThat(TOKEN_CALLS.get()).isEqualTo(1); // the OAuth token is cached
    }

    @Test
    void longClientNameIsCutTo30CharactersAndAnEllipsis() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        String name = "Aysel" + "a".repeat(35);
        publish(m, appointment(m, "2026-12-01T14:30", name));

        assertThat(await(1, token).get(0).message().path("notification").path("body").asString())
                .startsWith(name.substring(0, 30) + "… · ");
    }

    @Test
    void sameEventTwiceSendsOncePerDevice() throws Exception {
        Master m = master("az");
        String first = device(m.owner());
        String second = device(m.owner());
        UUID appointment = appointment(m, "2026-12-01T14:30", "Aysel");
        // Both deliveries race on the two push threads: the Redis claim lets one through per device.
        publish(m, appointment);
        publish(m, appointment);

        await(2, first, second);
        Thread.sleep(500);
        assertThat(calls(first, second)).hasSize(2);
    }

    @Test
    void noDevicesAndMissingAppointmentSendNothingAndRaiseNothing(CapturedOutput output) throws Exception {
        Master withoutDevices = master("az");
        publish(withoutDevices, appointment(withoutDevices, "2026-12-01T14:30", "Aysel"));
        Master m = master("az");
        String token = device(m.owner());
        publish(m, UUID.randomUUID()); // appointment deleted meanwhile

        Thread.sleep(500);
        assertThat(calls(token)).isEmpty();
        assertThat(output.getAll()).doesNotContain("push_error").doesNotContain("push_failed");
    }

    /** TECH-148 T-AC1: a silent device gets nothing even while its row is still there. */
    @Test
    void deviceSilentFor35DaysGetsNoPushBeforeItIsDeleted() throws Exception {
        Master m = master("az");
        String silent = device(m.owner());
        String seen = device(m.owner());
        lastSeen(silent, clock.instant().minus(Duration.ofDays(35).plusMinutes(1)));
        lastSeen(seen, clock.instant().minus(Duration.ofDays(34).plusHours(23)));

        assertThat(book(m, "2026-12-01T14:30", "Aysel").getResponse().getStatus()).isEqualTo(201);

        await(1, seen);
        Thread.sleep(500);
        assertThat(calls(silent)).isEmpty();
        assertThat(count("SELECT count(*) FROM devices WHERE user_id = ?", m.owner())).isEqualTo(2);
    }

    /** QA, TECH-148 T-AC3 to the end: the scheduled job of the running application, a new registration, a real send. */
    @Test
    void phoneDeletedByTheDailyJobGetsPushesAgainAfterRegistering() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        lastSeen(token, clock.instant().minus(Duration.ofDays(36)));
        List<Task> jobs = scheduled.getScheduledTasks().stream().map(ScheduledTask::getTask)
                .filter(task -> task.toString().endsWith("DeviceRetention.deleteStale")).toList();
        assertThat(jobs).hasSize(1);
        jobs.get(0).getRunnable().run();
        assertThat(count("SELECT count(*) FROM devices WHERE user_id = ?", m.owner())).isZero();

        MvcResult registered = mvc.perform(post("/v1/devices").contentType(MediaType.APPLICATION_JSON)
                .content("{\"fcmToken\":\"" + token + "\",\"platform\":\"android\"}")
                .header("Authorization", "Bearer " + jwtService.issueAccessToken(m.owner()))).andReturn();
        assertThat(registered.getResponse().getStatus()).isEqualTo(200);
        assertThat(book(m, "2026-12-01T14:30", "Aysel").getResponse().getStatus()).isEqualTo(201);

        await(1, token);
    }

    // ───────────── error handling ─────────────

    @Test
    void unavailableTwiceThenOkIsSentOnceAfterTwoRetries(CapturedOutput output) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        ANSWERS.add(new String[] {"503", error(503, "UNAVAILABLE")});
        ANSWERS.add(new String[] {"503", error(503, "UNAVAILABLE")});
        UUID appointment = appointment(m, "2026-12-01T14:30", "Aysel");
        publish(m, appointment);

        await(3, token);
        awaitLog(output, "push_sent");
        Thread.sleep(400);
        assertThat(calls(token)).hasSize(3);
        assertThat(output.getAll()).doesNotContain("push_failed");
    }

    @ParameterizedTest
    @ValueSource(strings = {"UNREGISTERED", "INVALID_ARGUMENT"})
    void invalidTokenDeletesTheDeviceWithoutRetry(String code) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        String kept = device(m.owner());
        ANSWERS.add(code.equals("UNREGISTERED") ? new String[] {"404", error(404, code)} : new String[] {"400", badRequest("message.token")});
        // The one scripted answer goes to whichever device is sent first.
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        await(2, token, kept);
        Thread.sleep(400);
        assertThat(calls(token, kept)).hasSize(2);
        assertThat(count("SELECT count(*) FROM devices WHERE user_id = ?", m.owner())).isEqualTo(1);
    }

    /** Leyla F-1: INVALID_ARGUMENT about another field (a bug in our payload) or without details never removes a device. */
    @ParameterizedTest
    @ValueSource(strings = {"field", "no-details", "not-json"})
    void otherBadRequestKeepsTheDeviceAndFailsWithoutRetry(String variant, CapturedOutput output) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        String body = switch (variant) {
            case "field" -> badRequest("message.android.ttl");
            case "no-details" -> "{\"error\":{\"code\":400,\"message\":\"x\",\"status\":\"INVALID_ARGUMENT\"}}";
            default -> "Bad Request";
        };
        ANSWERS.add(new String[] {"400", body});
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        await(1, token);
        awaitLog(output, "push_failed");
        Thread.sleep(400);
        assertThat(calls(token)).hasSize(1);
        assertThat(output.getAll()).contains(variant.equals("not-json") ? "code=HTTP_400" : "code=INVALID_ARGUMENT")
                .doesNotContain("push_device_removed");
        assertThat(count("SELECT count(*) FROM devices WHERE user_id = ?", m.owner())).isEqualTo(1);
    }

    /** Leyla F-4: a missing APNs key in Firebase is also 401, but our OAuth token is fine: no refresh, no retry. */
    @Test
    void thirdPartyAuthErrorFailsWithoutRetryOrTokenRefresh(CapturedOutput output) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        ANSWERS.add(new String[] {"401", error(401, "THIRD_PARTY_AUTH_ERROR")});
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        await(1, token);
        awaitLog(output, "push_failed");
        Thread.sleep(400);
        assertThat(calls(token)).hasSize(1);
        assertThat(TOKEN_CALLS.get()).isEqualTo(1);
        assertThat(output.getAll()).contains("code=THIRD_PARTY_AUTH_ERROR");
    }

    /** Leyla F-4: a refused key (400 invalid_grant) is logged as OAUTH_FAILED, not as Google being unreachable. */
    @Test
    void refusedKeyIsOauthFailedWithoutRetry(CapturedOutput output) throws Exception {
        TOKEN_STATUS.set(400);
        Master m = master("az");
        String token = device(m.owner());
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        awaitLog(output, "push_failed");
        Thread.sleep(400);
        assertThat(calls(token)).isEmpty();
        assertThat(TOKEN_CALLS.get()).isEqualTo(1);
        assertThat(output.getAll()).contains("code=OAUTH_FAILED").doesNotContain("code=UNREACHABLE");
    }

    // ───────────── D-82: only while the appointment is scheduled ─────────────

    @Test
    void cancelledAppointmentIsNotPushed(CapturedOutput output) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        UUID appointment = appointment(m, "2026-12-01T14:30", "Aysel");
        jdbc.update("UPDATE appointments SET status = 'cancelled', cancelled_at = now() WHERE id = ?", appointment);
        publish(m, appointment);

        awaitLog(output, "push_skipped_cancelled");
        Thread.sleep(200);
        assertThat(calls(token)).isEmpty();
    }

    @Test
    void appointmentCancelledBeforeARetryStopsTheRetries(CapturedOutput output) throws Exception {
        ReflectionTestUtils.setField(notifier, "retryDelays", List.of(Duration.ofMillis(800), Duration.ofMillis(800), Duration.ofMillis(800)));
        Master m = master("az");
        String token = device(m.owner());
        ANSWERS.add(new String[] {"503", error(503, "UNAVAILABLE")});
        UUID appointment = appointment(m, "2026-12-01T14:30", "Aysel");
        publish(m, appointment);

        await(1, token);
        jdbc.update("UPDATE appointments SET status = 'cancelled', cancelled_at = now() WHERE id = ?", appointment);
        awaitLog(output, "push_skipped_cancelled");
        assertThat(calls(token)).hasSize(1);
        assertThat(output.getAll()).doesNotContain("push_sent appointmentId=" + appointment);
    }

    @Test
    void fcmDownForAllRetriesKeepsTheBookingAndLogsPushFailed(CapturedOutput output) throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        for (int i = 0; i < 4; i++) {
            ANSWERS.add(new String[] {"500", error(500, "INTERNAL")});
        }
        MvcResult result = book(m, "2026-12-01T14:30", "Aysel");
        assertThat(result.getResponse().getStatus()).isEqualTo(201);

        await(4, token);
        awaitLog(output, "push_failed");
        Thread.sleep(400);
        assertThat(calls(token)).hasSize(4); // first try + 3 retries
        assertThat(output.getAll()).contains("code=INTERNAL").doesNotContain(token);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM devices WHERE user_id = ?", m.owner())).isEqualTo(1);
    }

    @Test
    void expiredOauthTokenIsFetchedAgainOnTheRetry() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        ANSWERS.add(new String[] {"401", error(401, "UNAUTHENTICATED")});
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        await(2, token);
        assertThat(TOKEN_CALLS.get()).isEqualTo(2);
    }

    @Test
    void redisDownStillSends(CapturedOutput output) throws Exception {
        @SuppressWarnings("unchecked")
        ValueOperations<String, String> values = mock(ValueOperations.class);
        when(values.setIfAbsent(anyString(), anyString(), any(Duration.class))).thenThrow(new RedisConnectionFailureException("down"));
        StringRedisTemplate failing = mock(StringRedisTemplate.class);
        when(failing.opsForValue()).thenReturn(values);
        ReflectionTestUtils.setField(notifier, "redis", failing);
        Master m = master("az");
        String token = device(m.owner());
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        await(1, token);
        awaitLog(output, "push_dedupe_unavailable");
    }

    @Test
    void retryDelaysAreTheSpecifiedOnes() {
        assertThat(BookingPushNotifier.RETRY_DELAYS)
                .containsExactly(Duration.ofSeconds(2), Duration.ofSeconds(10), Duration.ofSeconds(60));
    }

    // ───────────── security and contract ─────────────

    @Test
    void payloadHasOnlyTheAgreedFieldsAndNoPhoneNotesOrPrice() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        UUID appointment = appointment(m, "2026-12-01T14:30", "Aysel");
        Instant sent = clock.instant();
        publish(m, appointment);

        Call call = await(1, token).get(0);
        JsonNode message = call.message();
        String raw = message.toString();
        assertThat(raw).doesNotContain("+994").doesNotContain("557771234").doesNotContain(NOTES)
                .doesNotContain("27.50").doesNotContain("27.5").doesNotContain("AZN").doesNotContain("http");
        assertThat(fieldNames(message)).containsExactlyInAnyOrder("token", "notification", "data", "android", "apns");
        assertThat(fieldNames(message.path("data"))).containsExactlyInAnyOrder("type", "appointmentId");
        assertThat(message.path("data").path("type").asString()).isEqualTo("booking.created");
        assertThat(message.path("data").path("appointmentId").asString()).isEqualTo(appointment.toString());
        JsonNode android = message.path("android");
        assertThat(android.path("priority").asString()).isEqualTo("high");
        assertThat(android.path("ttl").asString()).isEqualTo("86400s");
        assertThat(android.path("notification").path("channel_id").asString()).isEqualTo("bookings");
        assertThat(android.path("notification").path("visibility").asString()).isEqualTo("PRIVATE");
        JsonNode apns = message.path("apns");
        assertThat(apns.path("headers").path("apns-priority").asString()).isEqualTo("10");
        assertThat(Long.parseLong(apns.path("headers").path("apns-expiration").asString()))
                .isBetween(sent.plusSeconds(86_400 - 5).getEpochSecond(), sent.plusSeconds(86_400 + 30).getEpochSecond());
        assertThat(apns.path("payload").path("aps").path("sound").asString()).isEqualTo("default");
    }

    @Test
    void configuredSenderIsTheStubWithoutFcmCredentials() {
        // application-test.yml: FCM_CREDENTIALS is empty, so nothing is ever sent from tests by default.
        assertThat(configuredSender).isInstanceOf(StubPushSender.class);
    }

    @Test
    void valuesWithTokensOrTextAreNotPrinted() {
        PushMessage message = new PushMessage("tok-secret", "Yeni online qeyd", "Aysel · Manikür", UUID.randomUUID(), Instant.now());
        assertThat(message.toString()).isEqualTo("PushMessage[***]");
        assertThat(new app.sheasy.devices.PushTarget(UUID.randomUUID(), "tok-secret", app.sheasy.auth.AppLocale.az).toString())
                .isEqualTo("PushTarget[***]");
    }

    // ───────────── QA (Idrak): edge cases ─────────────

    @Test
    void bookedAt2358ForTheNextDay0005SaysTomorrow() throws Exception {
        clock.startAt(baku("2026-11-30T23:58"));
        Master m = master("az");
        String token = device(m.owner());
        publish(m, appointment(m, "2026-12-01T00:05", "Aysel"));

        assertThat(await(1, token).get(0).message().path("notification").path("body").asString())
                .isEqualTo("Aysel · Manikür + Örtük · sabah, 00:05");
    }

    @Test
    void withoutBookedNameTheSavedClientNameIsShown() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        publish(m, appointment(m, "2026-12-01T14:30", null));

        assertThat(await(1, token).get(0).message().path("notification").path("body").asString())
                .isEqualTo("Saved name · Manikür + Örtük · sabah, 14:30");
    }

    @Test
    void tenDevicesOneUnregisteredTheOtherNineStillGetThePush() throws Exception {
        Master m = master("az");
        String[] tokens = new String[10];
        for (int i = 0; i < tokens.length; i++) {
            tokens[i] = device(m.owner());
        }
        ANSWERS.add(new String[] {"404", error(404, "UNREGISTERED")}); // whichever device is sent first
        publish(m, appointment(m, "2026-12-01T14:30", "Aysel"));

        await(10, tokens);
        Thread.sleep(400);
        assertThat(calls(tokens)).extracting(call -> call.message().path("token").asString())
                .containsExactlyInAnyOrder(tokens);
        assertThat(count("SELECT count(*) FROM devices WHERE user_id = ?", m.owner())).isEqualTo(9);
    }

    @Test
    void manualAppointmentByTheMasterIsNotPushed() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        String body = "{\"client\":{\"name\":\"Aysel\",\"phoneNumber\":\"+994501112233\"},\"serviceName\":\"Manikür\","
                + "\"durationMinutes\":60,\"startsAt\":\"" + baku("2026-12-01T14:30") + "\"}";
        MvcResult result = mvc.perform(post("/v1/appointments").contentType(MediaType.APPLICATION_JSON).content(body)
                .header("Authorization", "Bearer " + jwtService.issueAccessToken(m.owner()))).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(201);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ? AND source = 'manual'", m.business())).isEqualTo(1);

        Thread.sleep(800);
        assertThat(calls(token)).isEmpty();
    }

    @Test
    void replayedOnlineBookingWithTheSameIdempotencyKeyPushesOnce() throws Exception {
        Master m = master("az");
        String token = device(m.owner());
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, m.business());
        String body = "{\"serviceId\":\"" + m.service() + "\",\"startsAt\":\"" + baku("2026-12-01T14:30")
                + "\",\"clientName\":\"Aysel\",\"clientPhone\":\"+99450" + ThreadLocalRandom.current().nextInt(1_000_000, 10_000_000)
                + "\",\"consentAccepted\":true,\"locale\":\"az\"}";
        String key = uniqueKey();
        String deviceId = uniqueKey();
        String ip = "10.8." + ThreadLocalRandom.current().nextInt(256) + "." + ThreadLocalRandom.current().nextInt(1, 255);
        for (int i = 0; i < 2; i++) {
            MvcResult result = mvc.perform(post("/v1/public/masters/" + slug + "/bookings").contentType(MediaType.APPLICATION_JSON)
                    .content(body).header("Idempotency-Key", key).header("X-Device-Id", deviceId).with(r -> {
                        r.setRemoteAddr(ip);
                        return r;
                    })).andReturn();
            assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(201);
            if (i == 0) {
                await(1, token);
            }
        }

        Thread.sleep(800);
        assertThat(calls(token)).hasSize(1);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
    }

    // ───────────── helpers ─────────────

    private Master master(String locale) {
        UUID owner = createUser("timestamptz '2026-01-01 00:00:00+00'");
        jdbc.update("UPDATE users SET locale = ? WHERE id = ?", locale, owner);
        UUID business = createBusiness(owner);
        jdbc.update("UPDATE businesses SET display_name = 'Aynur Nails', contact_phone = '+994557770000', sectors = '{manicure}' "
                + "WHERE id = ?", business);
        for (int weekday = 1; weekday <= 7; weekday++) {
            jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, ?, '10:00', '18:00')",
                    business, weekday);
        }
        UUID service = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active) "
                + "VALUES (?, ?, 'Manikür + Örtük', 60, 27.50, true)", service, business);
        return new Master(business, owner, service);
    }

    private String device(UUID owner) {
        String token = "tok-" + UUID.randomUUID();
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'android')", UUID.randomUUID(), owner, token);
        return token;
    }

    private void lastSeen(String token, Instant at) {
        jdbc.update("UPDATE devices SET last_seen_at = ? WHERE fcm_token = ?", Timestamp.from(at), token);
    }

    /** An online appointment with a client phone, notes and a price, none of which may reach the push. */
    private UUID appointment(Master m, String localStart, String bookedName) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number, notes) VALUES (?, ?, 'Saved name', ?, ?)",
                client, m.business(), PHONE, NOTES);
        UUID id = UUID.randomUUID();
        Instant starts = baku(localStart);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, price_amount, "
                        + "starts_at, ends_at, source, booked_name, notes) VALUES (?, ?, ?, ?, 'Manikür + Örtük', 60, 27.50, ?, ?, 'online', ?, ?)",
                id, m.business(), client, m.service(), Timestamp.from(starts), Timestamp.from(starts.plus(Duration.ofMinutes(60))),
                bookedName, NOTES);
        return id;
    }

    private void publish(Master m, UUID appointment) {
        events.publishEvent(new BookingCreated(m.business(), appointment));
    }

    private MvcResult book(Master m, String localStart, String name) throws Exception {
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, m.business());
        String body = "{\"serviceId\":\"" + m.service() + "\",\"startsAt\":\"" + baku(localStart) + "\",\"clientName\":\"" + name
                + "\",\"clientPhone\":\"+99450" + ThreadLocalRandom.current().nextInt(1_000_000, 10_000_000)
                + "\",\"consentAccepted\":true,\"locale\":\"az\"}";
        return mvc.perform(post("/v1/public/masters/" + slug + "/bookings").contentType(MediaType.APPLICATION_JSON).content(body)
                .header("Idempotency-Key", uniqueKey()).header("X-Device-Id", uniqueKey()).with(r -> {
                    r.setRemoteAddr("10.9." + ThreadLocalRandom.current().nextInt(256) + "." + ThreadLocalRandom.current().nextInt(1, 255));
                    return r;
                })).andReturn();
    }

    private static List<Call> calls(String... tokens) {
        Set<String> wanted = Set.of(tokens);
        return SENDS.stream().filter(call -> wanted.contains(call.message().path("token").asString())).toList();
    }

    private static List<Call> await(int count, String... tokens) throws InterruptedException {
        long deadline = System.nanoTime() + Duration.ofSeconds(10).toNanos();
        while (calls(tokens).size() < count && System.nanoTime() < deadline) {
            Thread.sleep(20);
        }
        assertThat(calls(tokens)).hasSizeGreaterThanOrEqualTo(count);
        return calls(tokens);
    }

    private static void awaitLog(CapturedOutput output, String text) throws InterruptedException {
        long deadline = System.nanoTime() + Duration.ofSeconds(10).toNanos();
        while (!output.getAll().contains(text) && System.nanoTime() < deadline) {
            Thread.sleep(20);
        }
        assertThat(output.getAll()).contains(text);
    }

    private long count(String sql, Object... args) {
        Long value = jdbc.queryForObject(sql, Long.class, args);
        return value == null ? 0 : value;
    }

    private static List<String> fieldNames(JsonNode node) {
        List<String> names = new ArrayList<>();
        node.properties().forEach(entry -> names.add(entry.getKey()));
        return names;
    }

    private static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }

    private static String error(int status, String code) {
        return "{\"error\":{\"code\":" + status + ",\"message\":\"x\",\"status\":\"" + (status == 404 ? "NOT_FOUND" : code)
                + "\",\"details\":[{\"@type\":\"type.googleapis.com/google.firebase.fcm.v1.FcmError\",\"errorCode\":\"" + code + "\"}]}}";
    }

    /** FCM's answer to an invalid field: FcmError INVALID_ARGUMENT plus google.rpc.BadRequest naming the field. */
    private static String badRequest(String field) {
        return "{\"error\":{\"code\":400,\"message\":\"x\",\"status\":\"INVALID_ARGUMENT\",\"details\":["
                + "{\"@type\":\"type.googleapis.com/google.firebase.fcm.v1.FcmError\",\"errorCode\":\"INVALID_ARGUMENT\"},"
                + "{\"@type\":\"type.googleapis.com/google.rpc.BadRequest\",\"fieldViolations\":[{\"field\":\"" + field
                + "\",\"description\":\"x\"}]}]}}";
    }

    private static HttpServer start() {
        try {
            HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.setExecutor(Executors.newCachedThreadPool());
            server.createContext("/token", exchange -> {
                exchange.getRequestBody().readAllBytes();
                TOKEN_CALLS.incrementAndGet();
                respond(exchange, TOKEN_STATUS.get(), TOKEN_STATUS.get() == 200
                        ? "{\"access_token\":\"ya29.test-access\",\"expires_in\":3599,\"token_type\":\"Bearer\"}"
                        : "{\"error\":\"invalid_grant\",\"error_description\":\"Invalid JWT Signature.\"}");
            });
            server.createContext("/v1/projects/" + TestFcmCredentials.PROJECT_ID + "/messages:send", exchange -> {
                String body = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
                try {
                    Thread.sleep(SEND_DELAY_MILLIS.get());
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
                String[] answer = ANSWERS.poll();
                SENDS.add(new Call(exchange.getRequestHeaders().getFirst("Authorization"), JSON.readTree(body).path("message")));
                respond(exchange, answer == null ? 200 : Integer.parseInt(answer[0]), answer == null ? OK : answer[1]);
            });
            server.start();
            return server;
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    private static void respond(com.sun.net.httpserver.HttpExchange exchange, int status, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().add("Content-Type", "application/json");
        exchange.sendResponseHeaders(status, bytes.length);
        exchange.getResponseBody().write(bytes);
        exchange.close();
    }
}
