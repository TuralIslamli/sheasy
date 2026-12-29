package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.appointments.AppointmentService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.context.ApplicationEvent;
import org.springframework.context.ApplicationListener;
import org.springframework.context.event.ApplicationEventMulticaster;
import org.springframework.context.PayloadApplicationEvent;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;
import org.springframework.test.web.servlet.MvcResult;

/** BOOKING-02 over HTTP (default config: captcha off, default mobile prefixes). Captcha: PublicMasterCaptchaTest. */
@ExtendWith(OutputCaptureExtension.class)
@RecordApplicationEvents
class PublicBookingApiTest extends BookingTestBase {

    @Autowired
    ApplicationEvents applicationEvents;

    @Autowired
    ApplicationEventMulticaster multicaster;

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    PublicBookingService service;

    @Autowired
    BookingLimits limits;

    // ───────────── validation ─────────────

    @Test
    void missingOrMalformedHeadersAreValidationErrors() throws Exception {
        Master m = master();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        error(book(m.slug(), body, null, uniqueKey(), randomIp()), 400, "VALIDATION_ERROR");
        error(book(m.slug(), body, uniqueKey(), null, randomIp()), 400, "VALIDATION_ERROR");
        error(book(m.slug(), body, "not-a-uuid", uniqueKey(), randomIp()), 400, "VALIDATION_ERROR");
        error(book(m.slug(), body, uniqueKey(), "1-1-1-1-1", randomIp()), 400, "VALIDATION_ERROR");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    @Test
    void invalidNamesAreValidationErrorsOfClientName() throws Exception {
        Master m = master();
        for (String name : List.of("A", "   ", "A\u200BB", "A".repeat(61))) {
            JsonNode json = error(book(m, body(m, WEDNESDAY_10, name, phone())), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(name).containsExactly("clientName");
        }
    }

    /** Tural 22.12 (AUD-02): the booked name is free text, like a client name. */
    @Test
    void digitsBracketsAndEmojiInTheNameAreAccepted() throws Exception {
        Master m = master();
        String phone = phone();
        JsonNode json = created(book(m, body(m, WEDNESDAY_10, "Nərmin 🌸 (2)", phone)));
        assertThat(json.path("clientName").asText()).isEqualTo("Nərmin 🌸 (2)");
    }

    /** PO 22.12 (PR #200): the public name reaches push and WhatsApp texts, so links and addresses are format. */
    @Test
    void aLinkOrAnAddressInThePublicNameIsFormat() throws Exception {
        Master m = master();
        for (String name : List.of("http://x.az", "Aysel hxxps://x.az", "www.x.az", "Aysel WWW.X.AZ", "a@b.az", "Aysel \uFF20x",
                "\uFF57\uFF57\uFF57\uFF0Ex")) {
            JsonNode json = error(book(m, body(m, WEDNESDAY_10, name, phone())), 400, "VALIDATION_ERROR");
            assertThat(json.path("details").path("fields").findValuesAsText("field")).as(name).containsExactly("clientName");
            assertThat(json.path("details").path("fields").findValuesAsText("code")).as(name).containsExactly("format");
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    /** Leyla (PR #200): a lone surrogate used to be stored as «?». Sent as a JSON escape, as a client would. */
    @Test
    void aLoneSurrogateInThePublicNameIsFormat() throws Exception {
        Master m = master();
        String json = JSON.writeValueAsString(body(m, WEDNESDAY_10, "NAME", phone())).replace("NAME", "Aysel\\ud83d");

        JsonNode error = error(book(m.slug(), json, uniqueKey(), uniqueKey(), randomIp()), 400, "VALIDATION_ERROR");

        assertThat(error.path("details").path("fields").findValuesAsText("code")).containsExactly("format");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    @Test
    void landlinePrefixIsPhoneNotAllowed() throws Exception {
        Master m = master();
        error(book(m, body(m, WEDNESDAY_10, "Aysel", "+994121234567")), 400, "PHONE_NOT_ALLOWED");
        JsonNode json = error(book(m, body(m, WEDNESDAY_10, "Aysel", "0501234567")), 400, "VALIDATION_ERROR");
        assertThat(json.path("details").path("fields").findValuesAsText("field")).containsExactly("clientPhone");
    }

    @Test
    void consentMustBeTrue() throws Exception {
        Master m = master();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        body.put("consentAccepted", false);
        error(book(m, body), 400, "CONSENT_REQUIRED");
        body.remove("consentAccepted");
        error(book(m, body), 400, "VALIDATION_ERROR");
    }

    @Test
    void wrongTypesAndExtremeValuesAre400Not500() throws Exception {
        Master m = master();
        List<Map.Entry<String, Object>> cases = List.of(Map.entry("serviceId", "x"), Map.entry("serviceId", 5),
                Map.entry("startsAt", "tomorrow"), Map.entry("startsAt", "+10000-01-01T00:00:00Z"),
                Map.entry("startsAt", "+999999999-12-31T23:59:59Z"), Map.entry("startsAt", "1970-01-01T00:00:00Z"),
                Map.entry("consentAccepted", Map.of()), Map.entry("locale", "de"), Map.entry("clientName", List.of("x")),
                Map.entry("clientPhone", 994501234567L), Map.entry("website", "x".repeat(201)),
                Map.entry("captchaToken", "x".repeat(2049)));
        for (Map.Entry<String, Object> c : cases) {
            Map<String, Object> body = body(m, WEDNESDAY_10);
            body.put(c.getKey(), c.getValue());
            error(book(m, body), 400, "VALIDATION_ERROR");
        }
        error(book(m.slug(), "{", uniqueKey(), uniqueKey(), randomIp()), 400, "VALIDATION_ERROR");
        error(book(m.slug(), "[]", uniqueKey(), uniqueKey(), randomIp()), 400, "VALIDATION_ERROR");
        // A valid date far in the future is a slot question, not a format one.
        Map<String, Object> far = body(m, WEDNESDAY_10);
        far.put("startsAt", "9999-12-31T23:45:00Z");
        error(book(m, far), 409, "SLOT_UNAVAILABLE");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    // ───────────── core logic ─────────────

    @Test
    void freeSlotIsBookedAndShownToTheMasterAsOnline() throws Exception {
        Master m = master();
        String phone = phone();

        JsonNode json = created(book(m, body(m, WEDNESDAY_10, "  Aysel   Məmmədova ", phone)));

        assertThat(json.fieldNames()).toIterable().containsExactlyInAnyOrder("bookingId", "status", "master", "serviceName",
                "durationMinutes", "priceAmount", "currency", "startsAt", "endsAt", "localDate", "localTime", "clientName");
        assertThat(json.path("status").asText()).isEqualTo("confirmed");
        assertThat(json.path("master").toString()).isEqualTo(
                "{\"displayName\":\"Aynur Nails\",\"phoneNumber\":\"+994557771234\",\"address\":null}");
        assertThat(json.path("serviceName").asText()).isEqualTo("Manikür");
        assertThat(json.path("durationMinutes").asInt()).isEqualTo(60);
        assertThat(json.path("priceAmount").asText()).isEqualTo("20.00");
        assertThat(json.path("currency").asText()).isEqualTo("AZN");
        assertThat(Instant.parse(json.path("startsAt").asText())).isEqualTo(baku(WEDNESDAY_10));
        assertThat(Instant.parse(json.path("endsAt").asText())).isEqualTo(baku("2026-12-02T11:00"));
        assertThat(json.path("localDate").asText()).isEqualTo("2026-12-02");
        assertThat(json.path("localTime").asText()).isEqualTo("10:00");
        assertThat(json.path("clientName").asText()).isEqualTo("Aysel Məmmədova");

        String id = json.path("bookingId").asText();
        MvcResult appointment = mvc.perform(get("/v1/appointments/" + id).header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m)))
                .andReturn();
        JsonNode view = JSON.readTree(appointment.getResponse().getContentAsString());
        assertThat(appointment.getResponse().getStatus()).isEqualTo(200);
        assertThat(view.path("source").asText()).isEqualTo("online");
        assertThat(view.path("status").asText()).isEqualTo("scheduled");
        assertThat(view.path("serviceName").asText()).isEqualTo("Manikür");
        assertThat(view.path("durationMinutes").asInt()).isEqualTo(60);
        assertThat(view.path("priceAmount").asText()).isEqualTo("20.00");
        assertThat(view.path("serviceId").asText()).isEqualTo(m.service().toString());
        assertThat(view.path("bookedName").isNull()).isTrue();
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE business_id = ? AND phone_number = ?", String.class,
                m.business(), phone)).isEqualTo("Aysel Məmmədova");
    }

    @Test
    void domainEventInTheTransactionHasNoClientData() throws Exception {
        Master m = master();
        String id = created(book(m, body(m, WEDNESDAY_10))).path("bookingId").asText();

        List<Map<String, Object>> rows = jdbc.queryForList("SELECT actor_user_id, entity_id, properties::text AS properties "
                + "FROM domain_events WHERE business_id = ? AND event_type = 'booking.created'", m.business());
        assertThat(rows).hasSize(1);
        assertThat(rows.get(0).get("actor_user_id")).isNull();
        assertThat(rows.get(0).get("entity_id").toString()).isEqualTo(id);
        JsonNode properties = JSON.readTree((String) rows.get(0).get("properties"));
        assertThat(properties.fieldNames()).toIterable().containsExactlyInAnyOrder("source", "durationMinutes", "leadTimeMinutes");
        assertThat(properties.path("source").asText()).isEqualTo("online");
        assertThat(properties.path("durationMinutes").asInt()).isEqualTo(60);
        // Monday 12:00 → Wednesday 10:00 = 46 h (the clock runs, so a minute less at most).
        assertThat(properties.path("leadTimeMinutes").asInt()).isBetween(46 * 60 - 1, 46 * 60);
    }

    @Test
    void masterNotReadyOrDisabledIsBookingUnavailable() throws Exception {
        Master noPhone = master();
        jdbc.update("UPDATE businesses SET contact_phone = NULL WHERE id = ?", noPhone.business());
        error(book(noPhone, body(noPhone, WEDNESDAY_10)), 409, "BOOKING_UNAVAILABLE");

        Master disabled = master();
        jdbc.update("UPDATE businesses SET booking_enabled = false WHERE id = ?", disabled.business());
        error(book(disabled, body(disabled, WEDNESDAY_10)), 409, "BOOKING_UNAVAILABLE");
    }

    @Test
    void unknownMasterOrServiceIsNotFound() throws Exception {
        Master m = master();
        Master other = master();
        error(book("no-such-master", body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), randomIp()), 404, "MASTER_NOT_FOUND");
        Map<String, Object> foreign = body(m, WEDNESDAY_10);
        foreign.put("serviceId", other.service().toString());
        error(book(m, foreign), 404, "SERVICE_NOT_FOUND");
        // Another active service keeps the master ready.
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active) "
                + "VALUES (?, ?, 'Pedikür', 60, 20, true)", UUID.randomUUID(), m.business());
        jdbc.update("UPDATE services SET is_active = false WHERE id = ?", m.service());
        error(book(m, body(m, WEDNESDAY_10)), 404, "SERVICE_NOT_FOUND");
    }

    @Test
    void decomposedClientNameIsStoredInNfc() throws Exception {
        Master m = master();
        String phone = phone();

        JsonNode json = created(book(m, body(m, WEDNESDAY_10, "Ce\u0301mile", phone)));

        assertThat(json.path("clientName").asText()).isEqualTo("C\u00E9mile");
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE business_id = ? AND phone_number = ?", String.class,
                m.business(), phone)).isEqualTo("C\u00E9mile");
    }

    @Test
    void typographicApostropheInClientNameIsStoredAsAscii() throws Exception {
        Master m = master();
        String phone = phone();

        JsonNode json = created(book(m, body(m, WEDNESDAY_10, "O\u2019Neil", phone)));

        assertThat(json.path("clientName").asText()).isEqualTo("O'Neil");
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE business_id = ? AND phone_number = ?", String.class,
                m.business(), phone)).isEqualTo("O'Neil");
    }

    @Test
    void existingPhoneKeepsTheClientNameAndStoresBookedName() throws Exception {
        Master m = master();
        String phone = phone();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, 'Leyla', ?)", UUID.randomUUID(),
                m.business(), phone);

        MvcResult known = book(m, body(m, WEDNESDAY_10, "Aysel", phone));
        MvcResult sameName = book(m, body(m, "2026-12-02T12:00", " leyla ", phone));
        MvcResult fresh = book(m, body(m, "2026-12-02T14:00", "Aysel", phone()));

        JsonNode first = created(known);
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE business_id = ? AND phone_number = ?", String.class,
                m.business(), phone)).isEqualTo("Leyla");
        assertThat(jdbc.queryForObject("SELECT booked_name FROM appointments WHERE id = ?::uuid", String.class,
                first.path("bookingId").asText())).isEqualTo("Aysel");
        assertThat(jdbc.queryForObject("SELECT booked_name FROM appointments WHERE id = ?::uuid", String.class,
                created(sameName).path("bookingId").asText())).isNull();
        // Rule 17: a known and a new phone give the same status and shape.
        assertThat(names(created(fresh))).isEqualTo(names(first));
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", m.business())).isEqualTo(2);
    }

    @Test
    void replayReturnsTheSameBodyAndCreatesOneAppointmentAndOneEvent() throws Exception {
        Master m = master();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        String key = uniqueKey();
        String device = uniqueKey();

        MvcResult first = book(m.slug(), body, key, device, randomIp());
        body.put("captchaToken", "ignored-in-the-hash");
        MvcResult replay = book(m.slug(), body, key, device, randomIp());

        String id = created(first).path("bookingId").asText();
        assertThat(replay.getResponse().getStatus()).isEqualTo(201);
        assertThat(replay.getResponse().getContentAsString()).isEqualTo(first.getResponse().getContentAsString());
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
        assertThat(applicationEvents.stream(BookingCreated.class).toList())
                .containsExactly(new BookingCreated(m.business(), UUID.fromString(id)));

        body.put("clientName", "Başqa Ad");
        error(book(m.slug(), body, key, device, randomIp()), 409, "IDEMPOTENCY_CONFLICT");
    }

    @Test
    void failedAttemptIsNotStoredSoTheKeyCanBeRetried() throws Exception {
        Master m = master();
        String key = uniqueKey();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        jdbc.update("UPDATE businesses SET booking_enabled = false WHERE id = ?", m.business());
        error(book(m.slug(), body, key, uniqueKey(), randomIp()), 409, "BOOKING_UNAVAILABLE");
        jdbc.update("UPDATE businesses SET booking_enabled = true WHERE id = ?", m.business());
        created(book(m.slug(), body, key, uniqueKey(), randomIp()));
    }

    @Test
    void onlineBookingRowHoldsHashesAndConsentOnly() throws Exception {
        Master m = master();
        String phone = phone();
        String device = uniqueKey();
        String ip = randomIp();
        Map<String, Object> body = body(m, WEDNESDAY_10, "Aysel", phone);
        body.put("locale", "ru");
        String id = created(book(m.slug(), body, uniqueKey(), device, ip)).path("bookingId").asText();

        Map<String, Object> row = jdbc.queryForMap("SELECT * FROM online_bookings WHERE appointment_id = ?::uuid", id);
        assertThat(row).doesNotContainValue(null);
        assertThat((String) row.get("client_phone_hash")).matches("^[0-9a-f]{64}$").isEqualTo(hasher.hash(phone));
        assertThat((String) row.get("ip_hash")).matches("^[0-9a-f]{64}$").isEqualTo(hasher.hash(ip));
        assertThat((String) row.get("device_hash")).matches("^[0-9a-f]{64}$").isEqualTo(hasher.hash(device));
        assertThat(row.get("locale")).isEqualTo("ru");
        assertThat(row.get("privacy_policy_version")).isEqualTo("2026-12-01");
        String all = jdbc.queryForObject("SELECT row_to_json(o)::text FROM online_bookings o WHERE appointment_id = ?::uuid",
                String.class, id);
        assertThat(all).doesNotContain("+994", phone.substring(4), device, ip, "Aysel");
    }

    @Test
    void breakDayOffOffGridAndLeadTimeAreSlotUnavailable() throws Exception {
        Master m = master();
        jdbc.update("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (?, ?, 3, '13:00', '14:00')",
                UUID.randomUUID(), m.business());
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (?, ?, '2026-12-03', '2026-12-03')",
                UUID.randomUUID(), m.business());

        error(book(m, body(m, "2026-12-02T13:00")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T12:30")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-03T10:00")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T10:05")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T09:45")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-11-30T12:30")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2027-01-01T10:00")), 409, "SLOT_UNAVAILABLE");
        Map<String, Object> seconds = body(m, WEDNESDAY_10);
        seconds.put("startsAt", baku(WEDNESDAY_10).plusSeconds(1).toString());
        error(book(m, seconds), 409, "SLOT_UNAVAILABLE");
        created(book(m, body(m, "2026-11-30T13:15")));
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
    }

    @Test
    void takenSlotIsSlotUnavailable() throws Exception {
        Master m = master();
        created(book(m, body(m, WEDNESDAY_10)));
        error(book(m, body(m, WEDNESDAY_10)), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T10:30")), 409, "SLOT_UNAVAILABLE");
        created(book(m, body(m, "2026-12-02T11:00")));
    }

    /** D-80: yesterday 23:00–23:50 with buffer 30 blocks today 00:00–00:20, for the booking and for GET slots. */
    @Test
    void appointmentOfThePreviousDayBlocksThroughItsBuffer() throws Exception {
        Master m = master();
        jdbc.update("UPDATE businesses SET buffer_minutes = 30 WHERE id = ?", m.business());
        jdbc.update("UPDATE working_days SET start_time = '00:00', end_time = '12:00' WHERE business_id = ? AND weekday = 3", m.business());
        seed(m.business(), hasher.hash(phone()), null, null, baku("2026-11-30T11:00"), baku("2026-12-01T23:00"));
        jdbc.update("UPDATE appointments SET duration_minutes = 50, ends_at = starts_at + interval '50 minutes' WHERE business_id = ?",
                m.business());

        MvcResult slots = mvc.perform(get("/v1/public/masters/" + m.slug() + "/slots").param("serviceId", m.service().toString())
                .param("from", "2026-12-02").param("to", "2026-12-02").with(r -> {
                    r.setRemoteAddr(randomIp());
                    return r;
                })).andReturn();
        List<String> times = JSON.readTree(slots.getResponse().getContentAsString()).path("days").get(0).path("slots")
                .findValuesAsText("localTime");
        assertThat(times).startsWith("00:30").doesNotContain("00:00", "00:15");

        error(book(m, body(m, "2026-12-02T00:00")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T00:15")), 409, "SLOT_UNAVAILABLE");
        created(book(m, body(m, "2026-12-02T00:30")));
    }

    @Test
    void honeypotIsRejectedAndStoresNothing() throws Exception {
        Master m = master();
        double before = honeypots();
        Map<String, Object> body = body(m, WEDNESDAY_10);
        body.put("website", "x");

        error(book(m, body), 422, "BOOKING_REJECTED");

        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", m.business())).isZero();
        assertThat(count("SELECT count(*) FROM online_bookings WHERE business_id = ?", m.business())).isZero();
        assertThat(honeypots()).isEqualTo(before + 1);
        body.put("website", "");
        created(book(m, body));
    }

    // ───────────── limits ─────────────

    /** TECH-137: without environment variables the limits are those of the spec. Overrides: ConfiguredBookingLimitsTest. */
    @Test
    void defaultLimitsMatchTheSpec() {
        assertThat(limits.l1PhoneMasterFuture).isEqualTo(2);
        assertThat(limits.l2PhoneDaily).isEqualTo(5);
        assertThat(limits.l3DeviceDaily).isEqualTo(5);
        assertThat(limits.l4IpHourly).isEqualTo(30);
        assertThat(limits.l4IpDaily).isEqualTo(100);
        assertThat(limits.l5MasterDaily).isEqualTo(20);
        assertThat(limits.l7IpMasterDaily).isEqualTo(8);
    }

    @Test
    void l1ThirdFutureBookingOfOnePhoneWithOneMaster() throws Exception {
        Master m = master();
        String phone = phone();
        created(book(m, body(m, "2026-12-02T10:00", "Aysel", phone)));
        created(book(m, body(m, "2026-12-02T12:00", "Aysel", phone)));
        limit(book(m, body(m, "2026-12-02T14:00", "Aysel", phone)));
        // A cancelled one no longer counts.
        jdbc.update("UPDATE appointments SET status = 'cancelled' WHERE business_id = ? AND starts_at = ?",
                m.business(), java.sql.Timestamp.from(baku("2026-12-02T10:00")));
        created(book(m, body(m, "2026-12-02T14:00", "Aysel", phone)));
    }

    @Test
    void l2AndL3SixthBookingOfOnePhoneOrDeviceIn24Hours() throws Exception {
        String phone = phone();
        for (int i = 0; i < 5; i++) {
            Master m = master();
            created(book(m, body(m, WEDNESDAY_10, "Aysel", phone)));
        }
        Master sixth = master();
        limit(book(sixth, body(sixth, WEDNESDAY_10, "Aysel", phone)));

        String device = uniqueKey();
        for (int i = 0; i < 5; i++) {
            Master m = master();
            created(book(m.slug(), body(m, WEDNESDAY_10), uniqueKey(), device, randomIp()));
        }
        limit(book(sixth.slug(), body(sixth, WEDNESDAY_10), uniqueKey(), device.toUpperCase(), randomIp()));
        // 24 h later the window is empty again.
        clock.advance(Duration.ofHours(24).plusMinutes(1));
        created(book(sixth.slug(), body(sixth, WEDNESDAY_10), uniqueKey(), device, randomIp()));
    }

    @Test
    void l4ThirtyFirstPostFromOneIpInAnHour() throws Exception {
        Master m = master();
        String ip = randomIp();
        Map<String, Object> honeypot = body(m, WEDNESDAY_10);
        honeypot.put("website", "x");
        for (int i = 0; i < 30; i++) {
            error(book(m.slug(), honeypot, uniqueKey(), uniqueKey(), ip), 422, "BOOKING_REJECTED");
        }
        limit(book(m.slug(), body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), ip));
        // IPv6 addresses of one /64 share the bucket.
        String v6 = "2001:db8:" + Integer.toHexString(1 + (int) (Math.random() * 60000)) + ":1::";
        for (int i = 0; i < 30; i++) {
            error(book(m.slug(), honeypot, uniqueKey(), uniqueKey(), v6 + Integer.toHexString(i + 1)), 422, "BOOKING_REJECTED");
        }
        limit(book(m.slug(), body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), v6 + "ff"));
    }

    @Test
    void l5TwentyFirstBookingOfAMasterLogsOneWarning(CapturedOutput output) throws Exception {
        Master m = master();
        Instant now = clock.instant();
        for (int i = 0; i < 20; i++) {
            seed(m.business(), hasher.hash(phone()), hasher.hash(uniqueKey()), hasher.hash(randomIp()), now.minusSeconds(60),
                    baku("2026-12-05T10:00").plus(Duration.ofHours(i)));
        }
        limit(book(m, body(m, WEDNESDAY_10)));
        limit(book(m, body(m, "2026-12-02T12:00")));

        String warning = "booking_master_daily_limit masterId=" + m.business();
        assertThat(output.getAll().split(java.util.regex.Pattern.quote(warning), -1)).hasSize(2);
        assertThat(output.getAll()).contains("booking_limit limit=L5 masterId=" + m.business());
    }

    /** TECH-44: the master's 2000 scheduled future appointments close online booking with the common limit answer. */
    @Test
    void futureAppointmentLimitOfTheMaster(CapturedOutput output) throws Exception {
        Master m = master();
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Seed')", client, m.business());
        Timestamp from = Timestamp.from(baku("2026-12-10T10:00"));
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, source) "
                + "SELECT gen_random_uuid(), ?, ?, 'X', 5, ?::timestamptz + i * interval '10 minutes', ?::timestamptz + i * interval '10 minutes' + interval '5 minutes', "
                + "'manual' FROM generate_series(0, ?) i", m.business(), client, from, from, AppointmentService.FUTURE_LIMIT - 2);

        created(book(m, body(m, WEDNESDAY_10)));
        limit(book(m, body(m, "2026-12-02T12:00")));
        assertThat(output.getAll()).contains("booking_limit limit=future masterId=" + m.business());
    }

    @Test
    void l7NinthBookingFromOneIpWithOneMasterButNotWithAnother() throws Exception {
        Master m = master();
        Master other = master();
        String ip = randomIp();
        for (String time : List.of("10:00", "11:00", "12:00", "13:00", "14:00", "15:00", "16:00", "17:00")) {
            created(book(m.slug(), body(m, "2026-12-02T" + time), uniqueKey(), uniqueKey(), ip));
        }
        limit(book(m.slug(), body(m, "2026-12-03T10:00"), uniqueKey(), uniqueKey(), ip));
        created(book(other.slug(), body(other, WEDNESDAY_10), uniqueKey(), uniqueKey(), ip));
    }

    /** Rule 11: every limit gives the same body except traceId (seeded state for each limit). */
    @Test
    void everyLimitGivesTheSameAnswer(CapturedOutput output) throws Exception {
        Instant now = clock.instant();
        Instant future = baku("2026-12-05T10:00");
        List<String> bodies = new ArrayList<>();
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
                case "L4" -> redis.opsForValue().set("rl:public:post:" + hasher.hash(ip) + ":h", "30", Duration.ofMinutes(5));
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
            assertThat(output.getAll()).as(limit).contains("booking_limit limit=" + limit);
            ObjectNode json = (ObjectNode) JSON.readTree(result.getResponse().getContentAsString());
            json.remove("traceId");
            bodies.add(json.toString());
        }
        assertThat(bodies).containsOnly("{\"code\":\"BOOKING_LIMIT_REACHED\",\"message\":\"Booking limit reached\"}");
    }

    // ───────────── security ─────────────

    @Test
    void logsCarryNoClientDataDeviceIdKeyOrToken(CapturedOutput output) throws Exception {
        Master m = master();
        String phone = "+99450" + "9137" + "246";
        String device = uniqueKey();
        String key = uniqueKey();
        Map<String, Object> body = body(m, WEDNESDAY_10, "Zülfiyyə Markerova", phone);
        body.put("captchaToken", "captcha-marker-token");
        created(book(m.slug(), body, key, device, randomIp()));
        created(book(m.slug(), body(m, "2026-12-02T12:00", "Zülfiyyə Markerova", phone), uniqueKey(), device, randomIp()));
        limit(book(m.slug(), body(m, "2026-12-02T14:00", "Zülfiyyə Markerova", phone), uniqueKey(), device, randomIp()));
        error(book(m.slug(), body(m, "2026-12-02T10:05", "Zülfiyyə Markerova", phone), uniqueKey(), device, randomIp()),
                409, "SLOT_UNAVAILABLE");

        assertThat(output.getAll()).contains("booking_limit limit=L1 masterId=" + m.business());
        assertThat(output.getAll()).doesNotContain("Zülfiyyə", "Markerova", phone, "9137246", "***7246", "captcha-marker-token",
                device, key, hasher.hash(phone), hasher.hash(device));
    }

    @Test
    void failingListenerDoesNotChangeThe201() throws Exception {
        Master m = master();
        ApplicationListener<ApplicationEvent> failing = event -> {
            if (event instanceof PayloadApplicationEvent<?> payload && payload.getPayload() instanceof BookingCreated) {
                throw new IllegalStateException("FCM down");
            }
        };
        multicaster.addApplicationListener(failing);
        try {
            created(book(m, body(m, WEDNESDAY_10)));
        } finally {
            multicaster.removeApplicationListener(failing);
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
    }

    // ───────────── helpers ─────────────

    private static void limit(MvcResult result) throws Exception {
        JsonNode json = error(result, 429, "BOOKING_LIMIT_REACHED");
        assertThat(json.has("details")).isFalse();
        assertThat(json.path("message").asText()).isEqualTo("Booking limit reached");
        assertThat(result.getResponse().getHeader(HttpHeaders.RETRY_AFTER)).isEqualTo("3600");
    }

    private static List<String> names(JsonNode json) {
        List<String> names = new ArrayList<>();
        json.fieldNames().forEachRemaining(names::add);
        return names;
    }

    private double honeypots() {
        var counter = service.registry().find(PublicBookingService.HONEYPOT_METRIC).counter();
        return counter == null ? 0 : counter.count();
    }

    /** TECH-65: nothing about a master or a booking may stay in a shared cache (a deleted page, a hidden address). */
    @Test
    void noPublicMasterResponseIsCacheable() throws Exception {
        Master m = master();
        String profile = "/v1/public/masters/" + m.slug();
        String slots = profile + "/slots?serviceId=" + m.service() + "&from=2026-12-02&to=";

        notCacheable(mvc.perform(get(profile)).andReturn(), 200);
        notCacheable(mvc.perform(get(slots + "2026-12-02")).andReturn(), 200);
        notCacheable(book(m, body(m, WEDNESDAY_10)), 201);
        notCacheable(book(m, Map.of()), 400);
        notCacheable(mvc.perform(get(slots + "2026-12-01")).andReturn(), 400);
        notCacheable(mvc.perform(get("/v1/public/masters/no-such-master")).andReturn(), 404);
        jdbc.update("UPDATE businesses SET booking_enabled = false WHERE id = ?", m.business());
        notCacheable(mvc.perform(get(profile)).andReturn(), 200);
        notCacheable(mvc.perform(get(slots + "2026-12-02")).andReturn(), 409);
    }

    private static void notCacheable(MvcResult result, int status) {
        assertThat(result.getResponse().getStatus()).isEqualTo(status);
        assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).contains("no-store").doesNotContain("public");
    }
}
