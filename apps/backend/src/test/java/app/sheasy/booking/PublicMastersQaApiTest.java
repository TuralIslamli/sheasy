package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.config.TimeConfig;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.net.URI;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * QA boundaries of BOOKING-01 over HTTP (Idrak). Each test fixes the clock before writing data; every request has its
 * own random IP, so the per-IP limit never interferes.
 */
class PublicMastersQaApiTest extends IntegrationTest {

    private static final String WEDNESDAY = "2026-12-02";

    @Test
    void completedAndNoShowBlockTimeCancelledDoesNot() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        Master m = master();
        appointment(m.business, "completed", "2026-12-02T10:00", 60);
        appointment(m.business, "cancelled", "2026-12-02T11:00", 60);
        appointment(m.business, "no_show", "2026-12-02T12:00", 60);

        assertThat(localTimes(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)))).containsExactly("11:00", "13:00");
    }

    @Test
    void masterWhoseOnlyServiceIsInactiveIsNotBookable() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        Master m = master();
        jdbc.update("UPDATE services SET is_active = false WHERE id = ?", m.service);

        assertNotBookableButNamed(m);
        // Order 409 before 404: the inactive service id gives BOOKING_UNAVAILABLE, not SERVICE_NOT_FOUND.
        error(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 409, "BOOKING_UNAVAILABLE");
    }

    @Test
    void masterWithoutServicesIsNotBookable() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        Master m = master();
        jdbc.update("DELETE FROM services WHERE business_id = ?", m.business);

        assertNotBookableButNamed(m);
        error(send(slots(m.slug, UUID.randomUUID(), WEDNESDAY, WEDNESDAY)), 409, "BOOKING_UNAVAILABLE");
    }

    @Test
    void masterWithoutScheduleIsNotBookable() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        Master m = master();
        jdbc.update("DELETE FROM working_days WHERE business_id = ?", m.business);

        assertNotBookableButNamed(m);
        error(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 409, "BOOKING_UNAVAILABLE");
    }

    @Test
    void validationComesBeforeMasterNotFound() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        error(send(slots("no-such-master", UUID.randomUUID(), "2026-11-29", "2026-11-29")), 400, "VALIDATION_ERROR");
        error(send(slots("no-such-master", UUID.randomUUID(), WEDNESDAY, WEDNESDAY)), 404, "MASTER_NOT_FOUND");
    }

    @Test
    void historicalSlugInLowerAndUpperCaseGivesTheCurrentSlug() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        Master m = master();
        String old = "old-" + m.slug;
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", old, m.business);

        for (String requested : List.of(old, old.toUpperCase(), "Old-" + m.slug)) {
            MvcResult result = send(get("/v1/public/masters/{slug}", requested));
            assertThat(result.getResponse().getStatus()).as(requested).isEqualTo(200);
            assertThat(SpecSchemaContract.assertConforms("PublicMaster", result.getResponse().getContentAsString())
                    .path("slug").asText()).isEqualTo(m.slug);
            assertThat(localTimes(send(slots(requested, m.service, WEDNESDAY, WEDNESDAY)))).as(requested).hasSize(13);
        }
    }

    @Test
    void slugWithInvalidCharactersIsNotFoundNeverAServerError() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        for (String slug : List.of("aynur nails", "айнур", "aynur-нails", "ab", "a".repeat(31), "aynur'--")) {
            MvcResult result = send(get("/v1/public/masters/{slug}", slug));
            error(result, 404, "MASTER_NOT_FOUND");
            error(send(slots(slug, UUID.randomUUID(), WEDNESDAY, WEDNESDAY)), 404, "MASTER_NOT_FOUND");
        }
        // '%' arrives as %25, which the security firewall may reject before the controller: 400 is fine, 500 is not.
        MvcResult percent = send(get("/v1/public/masters/{slug}", "aynur%nails"));
        assertThat(percent.getResponse().getStatus()).isIn(400, 404);
        assertThat(percent.getResponse().getContentAsString()).doesNotContain("Exception", "at app.sheasy", "at org.");
    }

    /** TECH-10 (Leyla): NUL in the slug must not reach PostgreSQL (it rejects U+0000 with a 500). */
    @Test
    void nulInTheSlugIsRejectedNeverAServerError() throws Exception {
        clock.startAt(baku("2026-11-30T12:00"));
        for (String path : List.of("/v1/public/masters/a%00b",
                "/v1/public/masters/a%00b/slots?serviceId=" + UUID.randomUUID() + "&from=" + WEDNESDAY + "&to=" + WEDNESDAY)) {
            MvcResult result = send(get(URI.create(path)));
            assertThat(result.getResponse().getStatus()).as(path).isIn(400, 404);
            assertThat(result.getResponse().getContentAsString()).doesNotContain("Exception", "at app.sheasy", "at org.");
        }
    }

    @Test
    void fromIsTheBakuDateNotTheUtcDate() throws Exception {
        clock.startAt(baku("2026-12-02T23:59"));
        Master m = master();
        JsonNode lateEvening = slotsOk(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)));
        assertThat(lateEvening.path("days").get(0).path("slots")).as("today after the working day").isEmpty();
        assertThat(lateEvening.path("horizonEndDate").asText()).isEqualTo("2027-01-01");

        clock.startAt(baku("2026-12-03T00:30"));
        // 20:30 UTC of 2026-12-02, but in Baku 2026-12-02 is already yesterday.
        JsonNode error = error(send(slots(m.slug, m.service, WEDNESDAY, WEDNESDAY)), 400, "VALIDATION_ERROR");
        assertThat(error.path("details").path("fields").get(0).path("field").asText()).isEqualTo("from");
        assertThat(slotsOk(send(slots(m.slug, m.service, "2026-12-03", "2026-12-03"))).path("horizonEndDate").asText())
                .isEqualTo("2027-01-02");
    }

    // ───────────── helpers ─────────────

    record Master(UUID business, String slug, UUID service) {
    }

    /** Ready master: name, phone, sectors, Wednesday 10:00–14:00, buffer 0, one active 60-min service. */
    private Master master() {
        UUID business = createBusiness(createUser());
        jdbc.update("UPDATE businesses SET display_name = 'Aynur Nails', contact_phone = '+994557771234', "
                + "sectors = '{manicure,eyelash}', buffer_minutes = 0 WHERE id = ?", business);
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, 3, ?, ?)", business,
                LocalTime.parse("10:00"), LocalTime.parse("14:00"));
        UUID service = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, created_at) "
                + "VALUES (?, ?, 'Manikür', 60, 20, true, ?)", service, business, Timestamp.from(Instant.parse("2026-11-01T10:00:00Z")));
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
        return new Master(business, slug, service);
    }

    private void assertNotBookableButNamed(Master m) throws Exception {
        MvcResult result = send(get("/v1/public/masters/" + m.slug));
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode json = SpecSchemaContract.assertConforms("PublicMaster", result.getResponse().getContentAsString());
        assertThat(json.path("bookingAvailable").asBoolean()).isFalse();
        assertThat(json.path("services")).isEmpty();
        assertThat(json.path("displayName").asText()).isEqualTo("Aynur Nails");
        assertThat(json.path("sectors")).hasSize(2);
        assertThat(json.path("sectors").toString()).contains("\"manicure\"", "\"eyelash\"");
    }

    private void appointment(UUID business, String status, String localStart, int minutes) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, 'Aysel', NULL)", client, business);
        Instant start = baku(localStart);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, "
                        + "starts_at, ends_at, status, source) VALUES (?, ?, ?, 'Manikür', ?, 20, ?, ?, ?, 'manual')", UUID.randomUUID(),
                business, client, minutes, Timestamp.from(start), Timestamp.from(start.plus(Duration.ofMinutes(minutes))), status);
    }

    private static MockHttpServletRequestBuilder slots(String slug, Object serviceId, String from, String to) {
        return get("/v1/public/masters/{slug}/slots", slug).param("serviceId", serviceId.toString()).param("from", from).param("to", to);
    }

    private MvcResult send(MockHttpServletRequestBuilder request) throws Exception {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        String ip = "10." + random.nextInt(256) + "." + random.nextInt(256) + "." + random.nextInt(1, 255);
        return mvc.perform(request.with(r -> {
            r.setRemoteAddr(ip);
            return r;
        })).andReturn();
    }

    private static JsonNode slotsOk(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms("PublicSlotsResponse", content);
    }

    private static List<String> localTimes(MvcResult result) throws Exception {
        return slotsOk(result).path("days").get(0).path("slots").findValuesAsText("localTime");
    }

    private static JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    private static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }
}
