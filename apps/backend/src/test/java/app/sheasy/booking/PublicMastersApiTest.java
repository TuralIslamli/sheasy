package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.config.TimeConfig;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * BOOKING-01 over HTTP. The clock is fixed at 2026-11-30 12:00 Baku (Monday) before any data is written; no tokens
 * are needed. Every request has its own random IP unless a test sets one, so the per-IP limit of other tests never
 * interferes.
 */
@ExtendWith(OutputCaptureExtension.class)
class PublicMastersApiTest extends IntegrationTest {

    private static final String WEDNESDAY = "2026-12-02";
    private static final String VALID_KEY = "test-only-web-internal-key";

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    PublicGetLimit limit;

    @BeforeEach
    void fixedClock() {
        clock.startAt(baku("2026-11-30T12:00"));
    }

    // ───────────── profile ─────────────

    @Test
    void profileHasOnlyTheSpecFieldsAndActiveServicesInCreationOrder() throws Exception {
        Master m = master("10:00", "14:00", 0);
        UUID second = service(m.business, "Pedikür", 45, true, null, "2026-11-02T10:00:00Z");
        service(m.business, "Gizli", 30, false, null, "2026-11-03T10:00:00Z");
        service(m.business, "Silinmiş", 30, true, "2026-11-04T10:00:00Z", "2026-11-04T10:00:00Z");

        MvcResult result = send(get("/v1/public/masters/" + m.slug));

        JsonNode json = master(result);
        assertThat(json.fieldNames()).toIterable().containsExactlyInAnyOrder("slug", "displayName", "sectors", "timezone",
                "bookingAvailable", "captchaRequired", "services", "address");
        assertThat(json.path("slug").asText()).isEqualTo(m.slug);
        assertThat(json.path("displayName").asText()).isEqualTo("Aynur Nails");
        assertThat(json.path("sectors").toString()).isEqualTo("[\"manicure\"]");
        assertThat(json.path("timezone").asText()).isEqualTo("Asia/Baku");
        assertThat(json.path("bookingAvailable").asBoolean()).isTrue();
        assertThat(json.path("captchaRequired").asBoolean()).as("BOOKING_CAPTCHA_ENABLED default false").isFalse();
        assertThat(json.path("services").findValuesAsText("id")).containsExactly(m.service.toString(), second.toString());
        assertThat(json.path("services").get(0).toString())
                .isEqualTo("{\"id\":\"" + m.service + "\",\"name\":\"Manikür\",\"durationMinutes\":60,\"priceAmount\":\"20.00\",\"currency\":\"AZN\"}");
        assertThat(result.getResponse().getContentAsString()).doesNotContain("+994", "557771234", m.business.toString());
        assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).isEqualTo("max-age=60, public");
    }

    @Test
    void historicalSlugGivesTheCurrentOneAndSlugIsCaseInsensitive() throws Exception {
        Master m = master("10:00", "14:00", 0);
        String old = "old-" + m.slug;
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", old, m.business);

        assertThat(master(send(get("/v1/public/masters/" + old))).path("slug").asText()).isEqualTo(m.slug);
        assertThat(master(send(get("/v1/public/masters/" + m.slug.toUpperCase()))).path("slug").asText()).isEqualTo(m.slug);
        assertThat(slotsOk(send(slots(old, m.service, WEDNESDAY, WEDNESDAY))).path("days")).hasSize(1);
    }

    @Test
    void unknownOrDeletedSlugIsMasterNotFound() throws Exception {
        Master m = master("10:00", "14:00", 0);
        String gone = "gone-" + UUID.randomUUID().toString().substring(0, 8);
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, NULL, 'manual')", gone);

        for (String slug : List.of("no-such-master", gone)) {
            MvcResult notFound = send(get("/v1/public/masters/" + slug));
            error(notFound, 404, "MASTER_NOT_FOUND");
            assertNotPublic(notFound);
            error(send(slots(slug, m.service, WEDNESDAY, WEDNESDAY)), 404, "MASTER_NOT_FOUND");
        }
    }

    @Test
    void masterWithoutNameIsNotBookable() throws Exception {
        Master m = master("10:00", "14:00", 0);
        jdbc.update("UPDATE businesses SET display_name = NULL WHERE id = ?", m.business);

        JsonNode json = master(send(get("/v1/public/masters/" + m.slug)));
        assertThat(json.has("displayName")).isTrue();
        assertThat(json.path("displayName").isNull()).isTrue();
        assertThat(json.path("bookingAvailable").asBoolean()).isFalse();
        assertThat(json.path("services")).isEmpty();
        error(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 409, "BOOKING_UNAVAILABLE");
    }

    @Test
    void masterWithoutContactPhoneIsNotBookable() throws Exception {
        Master m = master("10:00", "14:00", 0);
        jdbc.update("UPDATE businesses SET contact_phone = NULL WHERE id = ?", m.business);

        JsonNode json = master(send(get("/v1/public/masters/" + m.slug)));
        assertThat(json.path("bookingAvailable").asBoolean()).isFalse();
        assertThat(json.path("services")).isEmpty();
        assertThat(json.path("displayName").asText()).isEqualTo("Aynur Nails");
        error(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 409, "BOOKING_UNAVAILABLE");
    }

    @Test
    void bookingDisabledGivesBookingUnavailable() throws Exception {
        Master m = master("10:00", "14:00", 0);
        jdbc.update("UPDATE businesses SET booking_enabled = false WHERE id = ?", m.business);

        assertThat(master(send(get("/v1/public/masters/" + m.slug))).path("bookingAvailable").asBoolean()).isFalse();
        error(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 409, "BOOKING_UNAVAILABLE");
    }

    // ───────────── slots ─────────────

    @Test
    void v1BufferAroundAnAppointment() throws Exception {
        Master m = master("10:00", "14:00", 15);
        appointment(m.business, "scheduled", "2026-12-02T11:00", 60);

        assertThat(localTimes(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 0))
                .containsExactly("12:15", "12:30", "12:45", "13:00");
    }

    @Test
    void v5ManualAppointmentOutsideHoursBlocksAndV6CancelledDoesNot() throws Exception {
        Master m = master("10:00", "12:00", 0);
        jdbc.update("UPDATE services SET duration_minutes = 30 WHERE id = ?", m.service);
        UUID early = appointment(m.business, "scheduled", "2026-12-02T09:00", 90);
        appointment(m.business, "cancelled", "2026-12-02T10:30", 60);

        MvcResult result = send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY));

        assertThat(localTimes(result, 0)).containsExactly("10:30", "10:45", "11:00", "11:15", "11:30");
        // Rule 12: no appointment ids, client data or reasons.
        assertThat(result.getResponse().getContentAsString()).doesNotContain(early.toString(), "Aysel", "scheduled", "manual");
    }

    @Test
    void v9NonWorkingWeekdayHasNoSlots() throws Exception {
        Master m = master("10:00", "14:00", 0);
        jdbc.update("UPDATE working_days SET weekday = 4 WHERE business_id = ?", m.business);

        assertThat(localTimes(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 0)).isEmpty();
    }

    @Test
    void v11BreakAndStartsAtInUtc() throws Exception {
        Master m = master("10:00", "18:00", 0);
        jdbc.update("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (?, ?, 3, ?, ?)",
                UUID.randomUUID(), m.business, LocalTime.parse("13:00"), LocalTime.parse("14:00"));

        JsonNode json = slotsOk(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)));

        List<String> times = new ArrayList<>(json.path("days").get(0).path("slots").findValuesAsText("localTime"));
        assertThat(times).hasSize(22).startsWith("10:00").contains("12:00", "14:00", "17:00").doesNotContain("12:15", "13:30");
        JsonNode first = json.path("days").get(0).path("slots").get(0);
        assertThat(first.path("startsAt").asText()).isEqualTo("2026-12-02T06:00:00Z");
        assertThat(first.fieldNames()).toIterable().containsExactly("startsAt", "localTime");
        assertThat(json.path("serviceId").asText()).isEqualTo(m.service.toString());
        assertThat(json.path("timezone").asText()).isEqualTo("Asia/Baku");
        assertThat(json.path("horizonEndDate").asText()).isEqualTo("2026-12-30");
    }

    @Test
    void v13DayOffDateLooksLikeAFullyBookedDate() throws Exception {
        Master m = master("10:00", "14:00", 0);
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, 4, ?, ?)", m.business,
                LocalTime.parse("10:00"), LocalTime.parse("14:00"));
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date, label) VALUES (?, ?, '2026-12-01', '2026-12-02', 'Məzuniyyət')",
                UUID.randomUUID(), m.business);
        appointment(m.business, "scheduled", "2026-12-03T10:00", 240);

        MvcResult result = send(slots(m.slug, m.service, WEDNESDAY, "2026-12-03"));

        JsonNode days = slotsOk(result).path("days");
        assertThat(days.get(0).toString()).isEqualTo("{\"date\":\"2026-12-02\",\"slots\":[]}");
        assertThat(days.get(1).toString()).isEqualTo("{\"date\":\"2026-12-03\",\"slots\":[]}");
        assertThat(result.getResponse().getContentAsString()).doesNotContain("Məzuniyyət", "2026-12-01", "label", "reason");
    }

    @Test
    void sevenDatesInOrderIncludingEmptyOnes() throws Exception {
        Master m = master("10:00", "14:00", 0);

        MvcResult result = send(slots(m.slug, m.service, WEDNESDAY, "2026-12-08"));

        JsonNode days = slotsOk(result).path("days");
        assertThat(days.findValuesAsText("date")).containsExactly("2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05",
                "2026-12-06", "2026-12-07", "2026-12-08");
        assertThat(days.get(0).path("slots")).hasSize(13);
        for (int i = 1; i < 7; i++) {
            assertThat(days.get(i).path("slots")).as("Thursday … Tuesday are not working days").isEmpty();
        }
        assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).isEqualTo("no-store");
    }

    @Test
    void datesBeyondTheHorizonAreEmpty() throws Exception {
        Master m = master("10:00", "14:00", 0);

        JsonNode days = slotsOk(send(slots(m.slug, m.service, "2026-12-30", "2027-01-05"))).path("days");

        assertThat(days).hasSize(7);
        assertThat(days.get(0).path("slots")).as("2026-12-30 = today + 30 (Wednesday)").hasSize(13);
        for (int i = 1; i < 7; i++) {
            assertThat(days.get(i).path("slots")).isEmpty();
        }
    }

    @Test
    void serviceMustBeActiveNotDeletedAndOfThisMaster() throws Exception {
        Master m = master("10:00", "14:00", 0);
        Master other = master("10:00", "14:00", 0);
        UUID inactive = service(m.business, "Gizli", 30, false, null, "2026-11-03T10:00:00Z");
        UUID deleted = service(m.business, "Silinmiş", 30, true, "2026-11-04T10:00:00Z", "2026-11-04T10:00:00Z");

        for (UUID id : List.of(inactive, deleted, other.service, UUID.randomUUID())) {
            error(send(slots(m.slug, id, WEDNESDAY, WEDNESDAY)), 404, "SERVICE_NOT_FOUND");
        }
    }

    @Test
    void invalidParametersAreValidationErrors() throws Exception {
        Master m = master("10:00", "14:00", 0);
        String service = m.service.toString();

        assertInvalid(send(slots(m.slug, service, "2026-11-29", "2026-11-30")), "from", "min");
        assertInvalid(send(slots(m.slug, service, WEDNESDAY, "2026-12-09")), "to", "max");
        assertInvalid(send(slots(m.slug, service, WEDNESDAY, "2026-12-01")), "to", "min");
        assertInvalid(send(slots(m.slug, "not-a-uuid", WEDNESDAY, WEDNESDAY)), "serviceId", "format");
        assertInvalid(send(slots(m.slug, service, "2026-02-30", WEDNESDAY)), "from", "format");
        assertInvalid(send(slots(m.slug, service, "02.12.2026", WEDNESDAY)), "from", "format");
        assertInvalid(send(get("/v1/public/masters/" + m.slug + "/slots").param("serviceId", service).param("from", WEDNESDAY)),
                "to", "required");
        // Extreme dates (lesson of PROFILE-05): 400, never 500.
        assertInvalid(send(slots(m.slug, service, "+999999999-12-25", "+999999999-12-31")), "from", "format");
        assertInvalid(send(slots(m.slug, service, WEDNESDAY, "+999999999-12-31")), "to", "format");
        assertThat(fields(send(slots(m.slug, service, "-999999999-01-01", WEDNESDAY)))).anyMatch(f -> f.startsWith("from:"));
        assertThat(slotsOk(send(slots(m.slug, service, "9999-12-25", "9999-12-31"))).path("days")).hasSize(7);
    }

    // ───────────── limits, internal key, logs ─────────────

    @Test
    void the121stGetInAMinuteFromOneIpIsRateLimited() throws Exception {
        Master m = master("10:00", "14:00", 0);
        String ip = randomIp();
        for (int i = 0; i < 60; i++) {
            assertThat(send(get("/v1/public/masters/" + m.slug), ip, null).getResponse().getStatus()).isEqualTo(200);
            assertThat(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY), ip, null).getResponse().getStatus()).isEqualTo(200);
        }

        MvcResult limited = send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY), ip, null);

        error(limited, 429, "RATE_LIMITED");
        assertNotPublic(limited);
        assertThat(Integer.parseInt(limited.getResponse().getHeader(HttpHeaders.RETRY_AFTER))).isBetween(1, 60);
        // Invalid requests count too (the limit runs before parameter parsing).
        error(send(slots(m.slug, "not-a-uuid", WEDNESDAY, WEDNESDAY), ip, null), 429, "RATE_LIMITED");
        assertThat(send(get("/v1/public/masters/" + m.slug), randomIp(), null).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void validInternalKeyUsesOneBucketOf600(CapturedOutput output) throws Exception {
        Master m = master("10:00", "14:00", 0);
        redis.delete(PublicGetLimit.INTERNAL_BUCKET);
        String ip = randomIp();
        for (int i = 0; i < 600; i++) {
            assertThat(send(get("/v1/public/masters/" + m.slug), ip, VALID_KEY).getResponse().getStatus()).as("request %d", i + 1)
                    .isEqualTo(200);
        }

        error(send(get("/v1/public/masters/" + m.slug), randomIp(), VALID_KEY), 429, "RATE_LIMITED");
        // The IP of the 600 internal requests still has its whole per-IP budget; slots never use the internal bucket.
        assertThat(send(get("/v1/public/masters/" + m.slug), ip, null).getResponse().getStatus()).isEqualTo(200);
        assertThat(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY), ip, VALID_KEY).getResponse().getStatus()).isEqualTo(200);
        redis.delete(PublicGetLimit.INTERNAL_BUCKET);
        assertThat(output.getAll()).doesNotContain(VALID_KEY);
    }

    @Test
    void wrongInternalKeyIsLimitedPerIpAndCounted(CapturedOutput output) throws Exception {
        Master m = master("10:00", "14:00", 0);
        String wrongKey = "wrong-key-" + UUID.randomUUID();
        String ip = randomIp();
        double before = invalidKeyCount();
        for (int i = 0; i < 120; i++) {
            assertThat(send(get("/v1/public/masters/" + m.slug), ip, wrongKey).getResponse().getStatus()).isEqualTo(200);
        }

        error(send(get("/v1/public/masters/" + m.slug), ip, wrongKey), 429, "RATE_LIMITED");
        assertThat(invalidKeyCount() - before).isEqualTo(121);
        // A missing key is not counted as invalid.
        send(get("/v1/public/masters/" + m.slug), randomIp(), null);
        assertThat(invalidKeyCount() - before).isEqualTo(121);
        assertThat(output.getAll()).doesNotContain(wrongKey);
    }

    @Test
    void ipv6IsLimitedPerSlash64() throws Exception {
        // TECH-02, Leyla F-2: a subscriber's whole /64 is one client; the next /64 is another.
        Master m = master("10:00", "14:00", 0);
        int group = ThreadLocalRandom.current().nextInt(1, 0xfffe);
        String prefix = "2001:db8:" + Integer.toHexString(group) + ":" + Integer.toHexString(group);
        String nextPrefix = "2001:db8:" + Integer.toHexString(group) + ":" + Integer.toHexString(group + 1);
        for (int i = 1; i <= 120; i++) {
            assertThat(send(get("/v1/public/masters/" + m.slug), prefix + "::" + Integer.toHexString(i), null).getResponse().getStatus())
                    .isEqualTo(200);
        }

        error(send(get("/v1/public/masters/" + m.slug), prefix + ":ffff:1:2:3", null), 429, "RATE_LIMITED");
        assertThat(send(get("/v1/public/masters/" + m.slug), nextPrefix + "::1", null).getResponse().getStatus())
                .as("another /64").isEqualTo(200);
    }

    @Test
    void masterNameIsNeverLogged(CapturedOutput output) throws Exception {
        // Leyla F-4, docs/SECURITY.md: a BOOKING task that shows the master name has a log-capture test with a name marker.
        Master m = master("10:00", "14:00", 0);
        String marker = "Qzxnamemarker Usta";
        jdbc.update("UPDATE businesses SET display_name = ? WHERE id = ?", marker, m.business);

        assertThat(master(send(get("/v1/public/masters/" + m.slug))).path("displayName").asText()).isEqualTo(marker);
        slotsOk(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)));
        error(send(slots(m.slug, UUID.randomUUID(), WEDNESDAY, WEDNESDAY)), 404, "SERVICE_NOT_FOUND");

        assertThat(output.getAll()).contains("\"path\":\"/v1/public/masters/" + m.slug + "\"").doesNotContain("Qzxnamemarker");
    }

    // ───────────── helpers ─────────────

    /** Leyla F-4: an error on a public route is never cacheable by a CDN. */
    private static void assertNotPublic(MvcResult result) {
        assertThat(String.valueOf(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL))).doesNotContain("public");
    }


    record Master(UUID business, String slug, UUID service) {
    }

    /** Ready master: name, phone, sector, Wednesday {@code start–end}, one active 60-min service of 20.00 AZN. */
    private Master master(String start, String end, int buffer) {
        UUID business = createBusiness(createUser());
        jdbc.update("UPDATE businesses SET display_name = 'Aynur Nails', contact_phone = '+994557771234', sectors = '{manicure}', "
                + "buffer_minutes = ? WHERE id = ?", buffer, business);
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, 3, ?, ?)", business,
                LocalTime.parse(start), LocalTime.parse(end));
        UUID service = service(business, "Manikür", 60, true, null, "2026-11-01T10:00:00Z");
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
        return new Master(business, slug, service);
    }

    private UUID service(UUID business, String name, int minutes, boolean active, String deletedAt, String createdAt) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, deleted_at, created_at) "
                        + "VALUES (?, ?, ?, ?, 20, ?, ?, ?)", id, business, name, minutes, active,
                deletedAt == null ? null : Timestamp.from(Instant.parse(deletedAt)), Timestamp.from(Instant.parse(createdAt)));
        return id;
    }

    private UUID appointment(UUID business, String status, String localStart, int minutes) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, 'Aysel', NULL)", client, business);
        UUID id = UUID.randomUUID();
        Instant start = baku(localStart);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, "
                        + "starts_at, ends_at, status, source) VALUES (?, ?, ?, 'Manikür', ?, 20, ?, ?, ?, 'manual')", id, business,
                client, minutes, Timestamp.from(start), Timestamp.from(start.plus(Duration.ofMinutes(minutes))), status);
        return id;
    }

    private static MockHttpServletRequestBuilder slots(String slug, Object serviceId, String from, String to) {
        return get("/v1/public/masters/" + slug + "/slots").param("serviceId", serviceId.toString()).param("from", from).param("to", to);
    }

    private MvcResult send(MockHttpServletRequestBuilder request) throws Exception {
        return send(request, randomIp(), null);
    }

    private MvcResult send(MockHttpServletRequestBuilder request, String ip, String internalKey) throws Exception {
        if (internalKey != null) {
            request.header(PublicGetLimit.INTERNAL_KEY_HEADER, internalKey);
        }
        return mvc.perform(request.with(r -> {
            r.setRemoteAddr(ip);
            return r;
        })).andReturn();
    }

    private static JsonNode master(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms("PublicMaster", content);
    }

    private static JsonNode slotsOk(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        JsonNode json = SpecSchemaContract.assertConforms("PublicSlotsResponse", content);
        assertThat(json.fieldNames()).toIterable().containsExactlyInAnyOrder("serviceId", "timezone", "horizonEndDate", "days");
        json.path("days").forEach(day -> assertThat(day.fieldNames()).toIterable().containsExactly("date", "slots"));
        return json;
    }

    private static List<String> localTimes(MvcResult result, int day) throws Exception {
        return slotsOk(result).path("days").get(day).path("slots").findValuesAsText("localTime");
    }

    private static JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    private static void assertInvalid(MvcResult result, String field, String code) throws Exception {
        assertThat(fields(result)).contains(field + ":" + code);
    }

    private static List<String> fields(MvcResult result) throws Exception {
        List<String> fields = new ArrayList<>();
        error(result, 400, "VALIDATION_ERROR").path("details").path("fields")
                .forEach(f -> fields.add(f.path("field").asText() + ":" + f.path("code").asText()));
        return fields;
    }

    private double invalidKeyCount() {
        var counter = limit.registry().find(PublicGetLimit.INTERNAL_KEY_INVALID).counter();
        return counter == null ? 0 : counter.count();
    }

    private static String randomIp() {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        return "10." + random.nextInt(256) + "." + random.nextInt(256) + "." + random.nextInt(1, 255);
    }

    private static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }
}
