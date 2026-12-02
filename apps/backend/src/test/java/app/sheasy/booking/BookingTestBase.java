package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.config.TimeConfig;
import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * BOOKING-02 helpers. The clock is fixed at Monday 2026-11-30 12:00 Baku before data is written; a master works every
 * weekday 10:00–18:00 and has one active 60-min service of 20.00 AZN. Every request gets its own random IP, device id,
 * idempotency key and phone unless a test sets one, so limits of other tests never interfere.
 */
abstract class BookingTestBase extends IntegrationTest {

    static final ObjectMapper JSON = new ObjectMapper();
    static final String WEDNESDAY_10 = "2026-12-02T10:00";

    @Autowired
    JwtService jwtService;

    @Autowired
    PiiHasher hasher;

    @BeforeEach
    void fixedClock() {
        clock.startAt(baku("2026-11-30T12:00"));
    }

    record Master(UUID business, UUID owner, String slug, UUID service) {
    }

    Master master() {
        // Tokens are issued at the fixed (earlier) clock: tokens_valid_after must be before it.
        UUID owner = createUser("timestamptz '2026-01-01 00:00:00+00'");
        UUID business = createBusiness(owner);
        jdbc.update("UPDATE businesses SET display_name = 'Aynur Nails', contact_phone = '+994557771234', sectors = '{manicure}' "
                + "WHERE id = ?", business);
        for (int weekday = 1; weekday <= 7; weekday++) {
            jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, ?, '10:00', '18:00')",
                    business, weekday);
        }
        UUID service = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active) "
                + "VALUES (?, ?, 'Manikür', 60, 20, true)", service, business);
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
        return new Master(business, owner, slug, service);
    }

    String token(Master m) {
        return jwtService.issueAccessToken(m.owner());
    }

    // ───────────── requests ─────────────

    static Map<String, Object> body(Master m, String localStart, String name, String phone) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("serviceId", m.service().toString());
        body.put("startsAt", baku(localStart).toString());
        body.put("clientName", name);
        body.put("clientPhone", phone);
        body.put("consentAccepted", true);
        body.put("locale", "az");
        return body;
    }

    static Map<String, Object> body(Master m, String localStart) {
        return body(m, localStart, "Aysel Məmmədova", phone());
    }

    MvcResult book(Master m, Map<String, Object> body) throws Exception {
        return book(m.slug(), body, uniqueKey(), uniqueKey(), randomIp());
    }

    MvcResult book(String slug, Object body, String key, String device, String ip) throws Exception {
        MockHttpServletRequestBuilder request = post("/v1/public/masters/" + slug + "/bookings")
                .contentType(MediaType.APPLICATION_JSON)
                .content(body instanceof String text ? text : JSON.writeValueAsString(body));
        if (key != null) {
            request.header("Idempotency-Key", key);
        }
        if (device != null) {
            request.header("X-Device-Id", device);
        }
        return mvc.perform(request.with(r -> {
            r.setRemoteAddr(ip);
            return r;
        })).andReturn();
    }

    static JsonNode created(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(201);
        return SpecSchemaContract.assertConforms("PublicBookingConfirmation", content);
    }

    static JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    // ───────────── data ─────────────

    /** An online booking written directly (for limits): appointment + {@code online_bookings} row with the given hashes. */
    void seed(UUID business, String phoneHash, String deviceHash, String ipHash, Instant createdAt, Instant startsAt) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Seed')", client, business);
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, "
                        + "source, created_at) VALUES (?, ?, ?, 'Manikür', 60, ?, ?, 'online', ?)", id, business, client,
                Timestamp.from(startsAt), Timestamp.from(startsAt.plus(Duration.ofMinutes(60))), Timestamp.from(createdAt));
        jdbc.update("INSERT INTO online_bookings (appointment_id, business_id, client_phone_hash, ip_hash, device_hash, locale, "
                        + "consent_accepted_at, privacy_policy_version, created_at) VALUES (?, ?, ?, ?, ?, 'az', ?, '2026-12-01', ?)",
                id, business, phoneHash, ipHash, deviceHash, Timestamp.from(createdAt), Timestamp.from(createdAt));
    }

    static String phone() {
        return "+99450" + ThreadLocalRandom.current().nextInt(1_000_000, 10_000_000);
    }

    static String randomIp() {
        ThreadLocalRandom random = ThreadLocalRandom.current();
        return "10." + random.nextInt(256) + "." + random.nextInt(256) + "." + random.nextInt(1, 255);
    }

    static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }

    long count(String sql, Object... args) {
        Long value = jdbc.queryForObject(sql, Long.class, args);
        return value == null ? 0 : value;
    }
}
