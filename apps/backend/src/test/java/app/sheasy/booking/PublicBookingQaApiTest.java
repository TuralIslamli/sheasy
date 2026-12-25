package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/**
 * QA boundaries of BOOKING-02 (Idrak). The clock is fixed by {@link BookingTestBase} (Monday 2026-11-30 12:00 Baku) or
 * moved explicitly in a test; the master works every day 10:00–18:00 with one 60-min service.
 */
class PublicBookingQaApiTest extends BookingTestBase {

    private final ExecutorService pool = Executors.newFixedThreadPool(4);

    @Autowired
    StringRedisTemplate redis;

    @AfterEach
    void stop() {
        pool.shutdownNow();
    }

    // ───────────── slot boundaries ─────────────

    @Test
    void lastFreeSlotOfTheDayIsBookedAndThenTheDayIsEmpty() throws Exception {
        Master m = master();
        manual(m, "2026-12-02T10:00", 420);

        assertThat(slotTimes(m, "2026-12-02")).containsExactly("17:00");
        created(book(m, body(m, "2026-12-02T17:00")));

        assertThat(slotTimes(m, "2026-12-02")).isEmpty();
        error(book(m, body(m, "2026-12-02T17:00")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T17:15")), 409, "SLOT_UNAVAILABLE");
    }

    @Test
    void leadTimeIsInclusiveAtExactly60MinutesAndExcludesAt59() throws Exception {
        // TestClock keeps running: start 0.5 s before 12:00, so 13:00 is 60 min + ≤ 0.5 s away (exact 60:00 is the unit test
        // SlotEngineQaBoundaryTest.leadTimeIsInclusiveAtExactly60MinutesAndExcludesAt59).
        clock.startAt(baku("2026-11-30T12:00").minusMillis(500));
        Master exact = master();
        created(book(exact, body(exact, "2026-11-30T13:00")));

        Master late = master();
        clock.startAt(baku("2026-11-30T12:01"));
        error(book(late, body(late, "2026-11-30T13:00")), 409, "SLOT_UNAVAILABLE");
        created(book(late, body(late, "2026-11-30T13:15")));
    }

    @Test
    void lastDayOfTheHorizonIsBookableAndTheNextIsNot() throws Exception {
        Master m = master();
        created(book(m, body(m, "2026-12-30T17:00")));
        error(book(m, body(m, "2026-12-31T10:00")), 409, "SLOT_UNAVAILABLE");
    }

    // ───────────── client book (CLIENT-01) ─────────────

    @Test
    void bookingLinksToTheKnownClientRaisesItAndShowsInTheMasterLists() throws Exception {
        Master m = master();
        String phone = phone();
        UUID leyla = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number, last_activity_at) VALUES (?, ?, 'Leyla', ?, ?)",
                leyla, m.business(), phone, Timestamp.from(baku("2026-10-01T10:00")));
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number, last_activity_at) VALUES (?, ?, 'Nərgiz', ?, ?)",
                UUID.randomUUID(), m.business(), phone(), Timestamp.from(baku("2026-11-20T10:00")));

        Instant before = clock.instant();
        String id = created(book(m, body(m, WEDNESDAY_10, "Aysel", phone))).path("bookingId").asText();
        Instant after = clock.instant();

        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", m.business())).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, leyla)).isEqualTo("Leyla");
        assertThat(jdbc.queryForObject("SELECT last_activity_at FROM clients WHERE id = ?", Timestamp.class, leyla).toInstant())
                .isBetween(before.truncatedTo(java.time.temporal.ChronoUnit.MICROS), after);

        JsonNode clients = master(m, get("/v1/clients"));
        assertThat(clients.path("items").get(0).path("name").asText()).isEqualTo("Leyla");
        assertThat(clients.path("items").get(1).path("name").asText()).isEqualTo("Nərgiz");

        JsonNode day = master(m, get("/v1/appointments").param("from", "2026-12-02").param("to", "2026-12-02"));
        assertThat(day.path("items")).hasSize(1);
        JsonNode item = day.path("items").get(0);
        assertThat(item.path("id").asText()).isEqualTo(id);
        assertThat(item.path("source").asText()).isEqualTo("online");
        assertThat(item.path("status").asText()).isEqualTo("scheduled");
        assertThat(item.path("bookedName").asText()).isEqualTo("Aysel");
        assertThat(item.path("client").path("name").asText()).isEqualTo("Leyla");
    }

    @Test
    void azerbaijaniCaseOfTheSameNameIsNotABookedName() throws Exception {
        Master m = master();
        String phone = phone();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, 'İlkin Əliyev', ?)", UUID.randomUUID(),
                m.business(), phone);
        String id = created(book(m, body(m, WEDNESDAY_10, "ilkin əliyev", phone))).path("bookingId").asText();
        assertThat(jdbc.queryForObject("SELECT booked_name FROM appointments WHERE id = ?::uuid", String.class, id)).isNull();
    }

    /** Audit row 21: AZ letters typed as Latin are the same name (TextFold), not a booked name. */
    @Test
    void latinTypedAzerbaijaniLettersAreNotABookedName() throws Exception {
        Master m = master();
        String phone = phone();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, 'Aysəl Şükürova', ?)", UUID.randomUUID(),
                m.business(), phone);
        String id = created(book(m, body(m, WEDNESDAY_10, "Aysel Sukurova", phone))).path("bookingId").asText();
        assertThat(jdbc.queryForObject("SELECT booked_name FROM appointments WHERE id = ?::uuid", String.class, id)).isNull();
    }

    /** TECH-64 B-4: the stored name is compared in the same form as the entered one; it is not rewritten. */
    @ParameterizedTest
    @CsvSource({"Aygu\u0308n S\u0327u\u0308ku\u0308rova, Aygün Şükürova,", "Aygün  Şükürova, Aygün Şükürova,", "Mə\u2019sumə, Mə'sumə,",
            "AYGÜN, aygun,", "Aygün, Leyla, Leyla"})
    void bookedNameIsOnlyAReallyDifferentName(String stored, String entered, String bookedName) throws Exception {
        Master m = master();
        String phone = phone();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, ?, ?)", UUID.randomUUID(),
                m.business(), stored, phone);

        created(book(m, body(m, WEDNESDAY_10, entered, phone)));

        JsonNode item = master(m, get("/v1/appointments").param("from", "2026-12-02").param("to", "2026-12-02")).path("items").get(0);
        assertThat(item.path("bookedName").asText(null)).isEqualTo(bookedName);
        assertThat(item.path("client").path("name").asText()).isEqualTo(stored);
    }

    /** TECH-64 B-1, B-2: the master sees the emoji exactly as the client entered it. */
    @ParameterizedTest
    @ValueSource(strings = {"Ana 🙂\u200D↔\uFE0F", "Ana 🏴\uDB40\uDC67\uDB40\uDC62\uDB40\uDC65\uDB40\uDC6E\uDB40\uDC67\uDB40\uDC7F"})
    void joinedEmojiAndTagFlagReachTheMasterUnchanged(String name) throws Exception {
        Master m = master();

        created(book(m, body(m, WEDNESDAY_10, name, phone())));

        JsonNode item = master(m, get("/v1/appointments").param("from", "2026-12-02").param("to", "2026-12-02")).path("items").get(0);
        assertThat(item.path("client").path("name").asText()).isEqualTo(name);
    }

    // ───────────── validation ─────────────

    @Test
    void phoneFormatsAndPrefixes() throws Exception {
        Master m = master();
        for (String bad : List.of("0551112233", "994551112233", "+994 55 111 22 33", "+99455111223", "+9945511122334", "+994-551112233")) {
            JsonNode json = error(book(m, body(m, WEDNESDAY_10, "Aysel", bad)), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(bad).containsExactly("clientPhone");
        }
        for (String landline : List.of("+994121234567", "+994401234567", "+994181234567")) {
            JsonNode json = error(book(m, body(m, WEDNESDAY_10, "Aysel", landline)), 400, "PHONE_NOT_ALLOWED");
            assertThat(json.has("details")).as(landline).isFalse();
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
        created(book(m, body(m, "2026-12-02T10:00", "Aysel", "+994101234567")));
        created(book(m, body(m, "2026-12-02T12:00", "Aysel", "+994701234567")));
    }

    @Test
    void namesWithNbspAzerbaijaniLettersAndApostrophe() throws Exception {
        Master m = master();
        assertThat(created(book(m, body(m, "2026-12-02T10:00", "Aysel Məmmədova", phone()))).path("clientName").asText())
                .isEqualTo("Aysel Məmmədova");
        assertThat(created(book(m, body(m, "2026-12-02T11:00", "O'Neil Şəhla-Nur", phone()))).path("clientName").asText())
                .isEqualTo("O'Neil Şəhla-Nur");
        assertThat(created(book(m, body(m, "2026-12-02T12:00", " Ülviyyə Ağayeva ", phone()))).path("clientName").asText())
                .isEqualTo("Ülviyyə Ağayeva");
        // D-81: the typographic apostrophe (iOS Smart Punctuation) is stored as the ASCII one.
        assertThat(created(book(m, body(m, "2026-12-02T13:00", "O’Neil", phone()))).path("clientName").asText())
                .isEqualTo("O'Neil");
        // NBSP is collapsed and stripped, so «Ə» + NBSP is one letter → too short.
        JsonNode json = error(book(m, body(m, "2026-12-02T13:00", "Ə ", phone())), 400, "VALIDATION_ERROR");
        assertThat(json.path("details").path("fields").findValuesAsText("field")).containsExactly("clientName");
    }

    @Test
    void localeOutsideAzRuEnIsValidationError() throws Exception {
        Master m = master();
        for (String locale : List.of("de", "AZ", "az-AZ", "")) {
            Map<String, Object> body = body(m, WEDNESDAY_10);
            body.put("locale", locale);
            JsonNode json = error(book(m, body), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(locale).containsExactly("locale");
        }
        Map<String, Object> missing = body(m, WEDNESDAY_10);
        missing.remove("locale");
        error(book(m, missing), 400, "VALIDATION_ERROR");
        for (String locale : List.of("az", "ru", "en")) {
            Map<String, Object> body = body(m, "2026-12-0" + (locale.equals("az") ? 2 : locale.equals("ru") ? 3 : 4) + "T10:00");
            body.put("locale", locale);
            created(book(m, body));
        }
    }

    @Test
    void honeypotWithASpaceIsRejected() throws Exception {
        Master m = master();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        body.put("website", " ");
        error(book(m, body), 422, "BOOKING_REJECTED");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", m.business())).isZero();
        body.remove("website");
        created(book(m, body));
    }

    // ───────────── idempotency ─────────────

    @Test
    void sameKeyFromAnotherDeviceAndIpIsAReplay() throws Exception {
        Master m = master();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        String key = uniqueKey();
        MvcResult first = book(m.slug(), body, key, uniqueKey(), randomIp());
        MvcResult other = book(m.slug(), body, key, uniqueKey(), randomIp());

        created(first);
        assertThat(other.getResponse().getStatus()).isEqualTo(201);
        assertThat(other.getResponse().getContentAsString()).isEqualTo(first.getResponse().getContentAsString());
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM online_bookings WHERE business_id = ?", m.business())).isEqualTo(1);
    }

    /** TTL 24 h: a replay with a minute left returns the stored 201; after expiry the retry is a new attempt (slot taken). */
    @Test
    void replayJustBeforeAndAfterTheTtl() throws Exception {
        Master m = master();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        String key = uniqueKey();
        String redisKey = "idem:booking:" + key;
        MvcResult first = book(m.slug(), body, key, uniqueKey(), randomIp());
        created(first);

        assertThat(redis.getExpire(redisKey, TimeUnit.SECONDS)).isBetween(86_400L - 60, 86_400L);

        redis.expire(redisKey, Duration.ofSeconds(60)); // 23 h 59 min later
        MvcResult beforeExpiry = book(m.slug(), body, key, uniqueKey(), randomIp());
        assertThat(beforeExpiry.getResponse().getStatus()).isEqualTo(201);
        assertThat(beforeExpiry.getResponse().getContentAsString()).isEqualTo(first.getResponse().getContentAsString());

        redis.expire(redisKey, Duration.ofMillis(1)); // 24 h 01 min later
        Thread.sleep(50);
        error(book(m.slug(), body, key, uniqueKey(), randomIp()), 409, "SLOT_UNAVAILABLE");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
    }

    /** Rule 6: a parallel request with the same key and body waits for the first one and gets its 201. */
    @Test
    void parallelRequestsWithOneKeyGiveOneBookingAndTheSameBody() throws Exception {
        for (int run = 0; run < 10; run++) {
            Master m = master();
            Map<String, Object> body = body(m, WEDNESDAY_10);
            String key = uniqueKey();
            List<MvcResult> results = race(List.of(() -> book(m.slug(), body, key, uniqueKey(), randomIp()),
                    () -> book(m.slug(), body, key, uniqueKey(), randomIp())));
            assertThat(results.get(0).getResponse().getStatus()).as("run %d", run).isEqualTo(201);
            assertThat(results.get(1).getResponse().getStatus()).as("run %d", run).isEqualTo(201);
            assertThat(results.get(1).getResponse().getContentAsString()).isEqualTo(results.get(0).getResponse().getContentAsString());
            assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).as("run %d", run).isEqualTo(1);
        }
    }

    // ───────────── L1 ─────────────

    @Test
    void l1IsFreedWhenTheMasterCancelsOneThroughTheApi() throws Exception {
        Master m = master();
        String phone = phone();
        String first = created(book(m, body(m, "2026-12-02T10:00", "Aysel", phone))).path("bookingId").asText();
        created(book(m, body(m, "2026-12-02T12:00", "Aysel", phone)));
        limit(book(m, body(m, "2026-12-02T14:00", "Aysel", phone)));

        MvcResult cancel = mvc.perform(post("/v1/appointments/" + first + "/status").contentType(MediaType.APPLICATION_JSON)
                .content("{\"status\":\"cancelled\"}").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn();
        assertThat(cancel.getResponse().getStatus()).as(cancel.getResponse().getContentAsString()).isEqualTo(200);

        created(book(m, body(m, "2026-12-02T14:00", "Aysel", phone)));
        limit(book(m, body(m, "2026-12-02T16:00", "Aysel", phone)));
    }

    @Test
    void l1CountsOnlyScheduledFutureBookings() throws Exception {
        Master m = master();
        String phone = phone();
        Instant now = clock.instant();
        seed(m.business(), hasher.hash(phone), null, null, now.minus(Duration.ofDays(3)), baku("2026-12-05T10:00"));
        seed(m.business(), hasher.hash(phone), null, null, now.minus(Duration.ofDays(3)), baku("2026-12-05T12:00"));
        seed(m.business(), hasher.hash(phone), null, null, now.minus(Duration.ofDays(3)), baku("2026-11-29T10:00"));
        seed(m.business(), hasher.hash(phone), null, null, now.minus(Duration.ofDays(3)), baku("2026-11-29T12:00"));
        jdbc.update("UPDATE appointments SET status = 'completed' WHERE business_id = ? AND starts_at = ?", m.business(),
                Timestamp.from(baku("2026-12-05T10:00")));
        jdbc.update("UPDATE appointments SET status = 'no_show' WHERE business_id = ? AND starts_at = ?", m.business(),
                Timestamp.from(baku("2026-12-05T12:00")));

        // 2 past scheduled + 1 completed + 1 no_show: none counts.
        created(book(m, body(m, "2026-12-02T10:00", "Aysel", phone)));
        created(book(m, body(m, "2026-12-02T12:00", "Aysel", phone)));
        limit(book(m, body(m, "2026-12-02T14:00", "Aysel", phone)));
    }

    // ───────────── unified limit answer ─────────────

    /** Rule 11: status, body (without traceId) and every header are the same for L1, L2, L3, L4, L5 and L7. */
    @Test
    void everyLimitGivesTheSameStatusBodyAndHeaders() throws Exception {
        Instant now = clock.instant();
        Instant future = baku("2026-12-05T10:00");
        List<String> bodies = new ArrayList<>();
        List<Map<String, List<String>>> headers = new ArrayList<>();
        for (String limit : List.of("L1", "L2", "L3", "L4", "L5", "L7")) {
            Master m = master();
            Master elsewhere = master();
            String phone = phone();
            String device = uniqueKey();
            String ip = randomIp();
            switch (limit) {
                case "L1" -> {
                    seed(m.business(), hasher.hash(phone), null, null, now.minus(Duration.ofDays(3)), future);
                    seed(m.business(), hasher.hash(phone), null, null, now.minus(Duration.ofDays(3)), future.plusSeconds(7200));
                }
                case "L2" -> {
                    for (int i = 0; i < 5; i++) {
                        seed(elsewhere.business(), hasher.hash(phone), null, null, now.minusSeconds(60), future.plusSeconds(3600L * i));
                    }
                }
                case "L3" -> {
                    for (int i = 0; i < 5; i++) {
                        seed(elsewhere.business(), hasher.hash(phone()), hasher.hash(device), null, now.minusSeconds(60),
                                future.plusSeconds(3600L * i));
                    }
                }
                case "L4" -> redis.opsForValue().set("rl:public:post:" + hasher.hash(ip) + ":d", "100", Duration.ofHours(1));
                case "L5" -> {
                    for (int i = 0; i < 20; i++) {
                        seed(m.business(), hasher.hash(phone()), null, null, now.minusSeconds(60), future.plusSeconds(3600L * i));
                    }
                }
                default -> {
                    for (int i = 0; i < 8; i++) {
                        seed(m.business(), hasher.hash(phone()), null, hasher.hash(ip), now.minusSeconds(60), future.plusSeconds(3600L * i));
                    }
                }
            }
            MvcResult result = book(m.slug(), body(m, WEDNESDAY_10, "Aysel", phone), uniqueKey(), device, ip);
            limit(result);
            ObjectNode json = (ObjectNode) JSON.readTree(result.getResponse().getContentAsString());
            json.remove("traceId");
            bodies.add(json.toString());
            Map<String, List<String>> map = new TreeMap<>(String.CASE_INSENSITIVE_ORDER);
            for (String name : result.getResponse().getHeaderNames()) {
                map.put(name, result.getResponse().getHeaders(name));
            }
            map.remove(HttpHeaders.CONTENT_LENGTH); // differs only with the traceId length
            headers.add(map);
        }
        assertThat(bodies).containsOnly("{\"code\":\"BOOKING_LIMIT_REACHED\",\"message\":\"Booking limit reached\"}");
        for (int i = 1; i < headers.size(); i++) {
            assertThat(headers.get(i)).as("headers of limit #%d vs L1", i).isEqualTo(headers.get(0));
        }
        assertThat(headers.get(0).get(HttpHeaders.RETRY_AFTER)).containsExactly("3600");
    }

    // ───────────── service deactivated at the same moment ─────────────

    @Test
    void deactivatedServiceIsNotFoundWhileTheMasterStaysBookable() throws Exception {
        Master m = master();
        secondService(m);
        assertThat(deactivate(m).getResponse().getStatus()).isEqualTo(200);
        error(book(m, body(m, WEDNESDAY_10)), 404, "SERVICE_NOT_FOUND");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    /** Deactivation and booking in the same second: either 404 and nothing stored, or 201 with the snapshot; never 500. */
    @Test
    void deactivationRacingABookingNeverFailsOrLosesTheSnapshot() throws Exception {
        for (int run = 0; run < 20; run++) {
            Master m = master();
            secondService(m);
            List<MvcResult> results = race(List.of(() -> book(m, body(m, WEDNESDAY_10)), () -> deactivate(m)));
            assertThat(results.get(1).getResponse().getStatus()).as("run %d deactivate", run).isEqualTo(200);
            int booking = results.get(0).getResponse().getStatus();
            assertThat(booking).as("run %d booking: %s", run, results.get(0).getResponse().getContentAsString()).isIn(201, 404);
            if (booking == 404) {
                error(results.get(0), 404, "SERVICE_NOT_FOUND");
                assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
            } else {
                String id = created(results.get(0)).path("bookingId").asText();
                assertThat(jdbc.queryForObject("SELECT service_name FROM appointments WHERE id = ?::uuid", String.class, id))
                        .isEqualTo("Manikür");
            }
        }
    }

    // ───────────── helpers ─────────────

    private void manual(Master m, String localStart, int minutes) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Manual')", client, m.business());
        Instant start = baku(localStart);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, "
                        + "source, created_at) VALUES (?, ?, ?, 'Manikür', ?, ?, ?, 'manual', ?)", UUID.randomUUID(), m.business(),
                client, minutes, Timestamp.from(start), Timestamp.from(start.plus(Duration.ofMinutes(minutes))),
                Timestamp.from(clock.instant()));
    }

    private void secondService(Master m) {
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active) "
                + "VALUES (?, ?, 'Pedikür', 60, 25, true)", UUID.randomUUID(), m.business());
    }

    private MvcResult deactivate(Master m) throws Exception {
        return mvc.perform(patch("/v1/services/" + m.service()).contentType(MediaType.APPLICATION_JSON).content("{\"isActive\":false}")
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn();
    }

    private List<String> slotTimes(Master m, String date) throws Exception {
        MvcResult slots = mvc.perform(get("/v1/public/masters/" + m.slug() + "/slots").param("serviceId", m.service().toString())
                .param("from", date).param("to", date).with(r -> {
                    r.setRemoteAddr(randomIp());
                    return r;
                })).andReturn();
        assertThat(slots.getResponse().getStatus()).as(slots.getResponse().getContentAsString()).isEqualTo(200);
        return JSON.readTree(slots.getResponse().getContentAsString()).path("days").get(0).path("slots").findValuesAsText("localTime");
    }

    private JsonNode master(Master m, org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder request)
            throws Exception {
        MvcResult result = mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(200);
        return JSON.readTree(result.getResponse().getContentAsString());
    }

    private List<MvcResult> race(List<Callable<MvcResult>> requests) throws Exception {
        CyclicBarrier barrier = new CyclicBarrier(requests.size());
        List<Future<MvcResult>> futures = new ArrayList<>();
        for (Callable<MvcResult> request : requests) {
            futures.add(pool.submit(() -> {
                barrier.await(10, TimeUnit.SECONDS);
                return request.call();
            }));
        }
        List<MvcResult> results = new ArrayList<>();
        for (Future<MvcResult> future : futures) {
            results.add(future.get(60, TimeUnit.SECONDS));
        }
        return results;
    }

    /** Idrak (QA) TECH-44: cancelled future and past rows do not count; a booking at the cap writes nothing. */
    @Test
    void futureCapCountsOnlyScheduledFutureAndRejectsWithoutWriting() throws Exception {
        Master m = master();
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Seed')", client, m.business());
        seed(m.business(), client, "scheduled", "2026-12-10T10:00", app.sheasy.appointments.AppointmentService.FUTURE_LIMIT - 1);
        seed(m.business(), client, "cancelled", "2026-12-25T10:00", 20);
        seed(m.business(), client, "scheduled", "2026-11-20T10:00", 20);

        created(book(m, body(m, WEDNESDAY_10)));
        int before = jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ?", Integer.class, m.business());
        limit(book(m, body(m, "2026-12-02T12:00")));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ?", Integer.class, m.business()))
                .isEqualTo(before);
    }

    private void seed(UUID business, UUID client, String status, String bakuStart, int n) {
        Timestamp from = Timestamp.from(baku(bakuStart));
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, status, source) "
                + "SELECT gen_random_uuid(), ?, ?, 'X', 5, ?::timestamptz + i * interval '10 minutes', "
                + "?::timestamptz + i * interval '10 minutes' + interval '5 minutes', ?, 'manual' FROM generate_series(0, ? - 1) i",
                business, client, from, from, status, n);
    }

    private static void limit(MvcResult result) throws Exception {
        JsonNode json = error(result, 429, "BOOKING_LIMIT_REACHED");
        assertThat(json.has("details")).isFalse();
        assertThat(result.getResponse().getHeader(HttpHeaders.RETRY_AFTER)).isEqualTo("3600");
    }

    /** Idrak (QA) TECH-06: invisible characters in the public booking client name → 400 format, nothing booked. */
    @Test
    void invisibleCharactersInClientNameAreFormat() throws Exception {
        Master m = master();
        for (String name : List.of("Ay\u3164sel", "Ay\u200Bsel", "\u115FAysel", "Aysel\uFFA0", "Ay\u00ADsel", "Ay\u202Esel", "\u3164\u3164",
                "\u200D\u200D", "\uFE0F\uFE0F", "\u2800\u2800", "\u034F\u034F", "A\u200DB", "A" + "\u0301".repeat(59))) {
            JsonNode json = error(book(m, body(m, "2026-12-02T10:00", name, phone())), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(name).containsExactly("clientName");
            assertThat(json.path("details").path("fields").findValuesAsText("code")).as(name).containsExactly("format");
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    /** Idrak (QA) AUD-02: the free client-name rule on the public page, at its edges. */
    @Test
    void anyVisibleClientNameIsBookedAndBadOnesAreNot() throws Exception {
        Master m = master();
        int hour = 10;
        for (String name : List.of("Aysel 2", "Leyla (salon)", "\uD83D\uDC69\u200D\uD83D\uDC67",
                "a".repeat(59) + "\uD83C\uDF38", "\uD83C\uDF38".repeat(60))) {
            assertThat(created(book(m, body(m, "2026-12-02T" + hour++ + ":00", name, phone()))).path("clientName").asText()).isEqualTo(name);
        }
        for (String name : List.of("", "   ", "A", "\uD83C\uDF38", "\uD83C\uDF38".repeat(61), "Ay\u0007sel", "Ay\u2066sel")) {
            JsonNode json = error(book(m, body(m, "2026-12-03T10:00", name, phone())), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(name).containsExactly("clientName");
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(5);
    }
}
