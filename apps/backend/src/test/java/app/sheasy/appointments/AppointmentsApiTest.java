package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.config.TimeConfig;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** APPT-01 acceptance criteria for create, edit, status and the one-appointment read (list: {@link AppointmentsListTest}). */
class AppointmentsApiTest extends AppointmentsTestBase {

    // ───────────── validation ─────────────

    @Test
    void clientIdAndClientTogetherOrNeitherIsInvalid() throws Exception {
        UUID existing = client(business, "Leyla", null);
        Instant at = slot(Duration.ofDays(2));
        String both = "{\"clientId\":\"" + existing + "\",\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}";
        String neither = "{\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}";

        assertInvalid(create(both), "client");
        assertInvalid(create(neither), "client");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", business)).isZero();
    }

    @Test
    void withoutAServiceTheNameAndTheDurationAreRequired() throws Exception {
        String at = slot(Duration.ofDays(2)).toString();
        assertInvalid(create("{\"client\":{\"name\":\"Aysel\"},\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}"), "serviceName");
        assertInvalid(create("{\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"X\",\"startsAt\":\"" + at + "\"}"), "durationMinutes");
        assertInvalid(create("{\"client\":{\"name\":\"Aysel\"},\"serviceName\":null,\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}"), "serviceName");
        assertInvalid(create("{\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"X\",\"durationMinutes\":30}"), "startsAt");
    }

    @ParameterizedTest
    @ValueSource(strings = {"2099-01-01T10:03:00Z", "2099-01-01T10:00:30Z", "2099-01-01T10:00:00.5Z", "2026-12-05T10:03:00Z", "2099-01-01T10:00:00Z"})
    void startsAtOffTheGridOrTooFarAheadIsInvalid(String startsAt) throws Exception {
        // Four are off the 5-minute grid (the 10:03 one in 2026 too), the last one is beyond now + 365 days.
        assertInvalid(create(body(Instant.parse("2099-01-01T10:00:00Z")).replace("2099-01-01T10:00:00Z", startsAt)), "startsAt");
    }

    @Test
    void startsAtBeyondTheRangeOfAYearIsInvalidInBothDirections() throws Exception {
        assertInvalid(create(body(slot(Duration.ofDays(400)))), "startsAt");
        assertInvalid(create(body(slot(Duration.ofDays(-400)))), "startsAt");
        appointment(create(body(slot(Duration.ofDays(360)))), 201);
        appointment(create(body(slot(Duration.ofDays(-360)))), 201);
    }

    @Test
    void startsAtMayCarryAnyOffset() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        String local = at.atZone(TimeConfig.BUSINESS_ZONE).toOffsetDateTime().toString();

        JsonNode created = appointment(create(body(at).replace(at.toString(), local)), 201);

        assertThat(Instant.parse(created.path("startsAt").asText())).isEqualTo(at);
    }

    @ParameterizedTest
    @ValueSource(strings = {"\"durationMinutes\":4", "\"durationMinutes\":7", "\"durationMinutes\":725", "\"durationMinutes\":0",
            "\"durationMinutes\":\"abc\"", "\"priceAmount\":\"10000.01\"", "\"priceAmount\":\"-1\"", "\"priceAmount\":\"abc\"",
            "\"priceAmount\":\"1.234\"", "\"priceAmount\":\"\"", "\"serviceName\":\"\"", "\"serviceName\":\"   \"",
            "\"allowOverlap\":\"maybe\"", "\"clientId\":\"not-a-uuid\"", "\"startsAt\":\"tomorrow\"",
            "\"startsAt\":5", "\"client\":\"Aysel\"", "\"client\":[]", "\"serviceId\":123"})
    void aWrongValueOrTypeInAnyPropertyIs400Not500(String override) throws Exception {
        String at = slot(Duration.ofDays(2)).toString();
        String body = "{\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + at + "\"," + override + "}";
        if (override.startsWith("\"client")) {
            body = "{" + override + ",\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}";
        }

        error(create(body), 400, "VALIDATION_ERROR");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", business)).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "[]", "null", "{", "\"text\"", "{\"startsAt\":", "{\"client\":{\"name\":\"Aysel\"}}{}"})
    void malformedBodiesAre400Not500(String body) throws Exception {
        error(create(body), 400, "VALIDATION_ERROR");
    }

    @ParameterizedTest
    @ValueSource(strings = {"{\"name\":null}", "{}", "{\"name\":\"A\"}", "{\"name\":\"   \"}", "{\"name\":\"A\\u034F\"}", "{\"name\":\"\\uFE0F\\uFE0F\"}", "{\"name\":[\"Aysel\"]}", "{\"name\":{}}",
            "{\"name\":\"Aysel\",\"phoneNumber\":\"+99450123456\"}", "{\"name\":\"Aysel\",\"phoneNumber\":\"0501234567\"}",
            "{\"name\":\"Aysel\",\"phoneNumber\":[]}", "{\"name\":\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"}"})
    void aBadNewClientIs400Not500(String client) throws Exception {
        String at = slot(Duration.ofDays(2)).toString();

        error(create("{\"client\":" + client + ",\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}"), 400, "VALIDATION_ERROR");
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isZero();
    }

    /** Tural 22.12 (AUD-02): a client name is the master's note, any visible characters. */
    @ParameterizedTest
    @ValueSource(strings = {"Aysel 2", "Leyla (salon)", "Nərmin 🌸", "Ana 👩‍👧", "07", "http://x.az", "www.x.az", "a@b.az"})
    void aNewClientNameMayHoldDigitsBracketsAndEmoji(String name) throws Exception {
        String at = slot(Duration.ofDays(2)).toString();

        JsonNode created = appointment(create("{\"client\":{\"name\":" + json(" " + name + " ") + "},\"serviceName\":\"X\","
                + "\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}"), 201);

        assertThat(created.path("client").path("name").asText()).isEqualTo(name);
    }

    @Test
    void notesOfFiveHundredCharactersAreAcceptedAndOneMoreIsNot() throws Exception {
        String at = slot(Duration.ofDays(2)).toString();
        String head = "{\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + at + "\",\"notes\":";

        assertThat(appointment(create(head + json("ə".repeat(500)) + "}"), 201).path("notes").asText()).hasSize(500);
        assertInvalid(create(head + json("ə".repeat(501)) + "}"), "notes");
    }

    @Test
    void whitespaceIsCollapsedThenStripped() throws Exception {
        String at = slot(Duration.ofDays(2)).toString();
        String body = "{\"client\":{\"name\":\"\\u00A0 Aysel\\u00A0\\u00A0Məmmədova \\u00A0\"},\"serviceName\":\"\\u00A0Man\\u00A0\\u00A0ikür\\u00A0\","
                + "\"durationMinutes\":30,\"startsAt\":\"" + at + "\"}";

        JsonNode created = appointment(create(body), 201);

        assertThat(created.path("client").path("name").asText()).isEqualTo("Aysel Məmmədova");
        assertThat(created.path("serviceName").asText()).isEqualTo("Man ikür");
    }

    @Test
    void aDecomposedClientNameIsStoredInNfc() throws Exception {
        String body = "{\"client\":{\"name\":\"Ce\\u0301mile\"},\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\""
                + slot(Duration.ofDays(2)) + "\"}";

        assertThat(appointment(create(body), 201).path("client").path("name").asText()).isEqualTo("C\u00E9mile");
    }

    // ───────────── create: core logic ─────────────

    @Test
    void aServiceGivesNameDurationAndPriceAndEndsAtIsStartPlusDuration() throws Exception {
        UUID service = service(business, "Pedikür", 60, "45.00");
        Instant at = slot(Duration.ofDays(3));

        JsonNode created = appointment(create("{\"clientId\":\"" + client(business, "Leyla", null) + "\",\"serviceId\":\"" + service
                + "\",\"startsAt\":\"" + at + "\"}"), 201);

        assertThat(created.path("serviceName").asText()).isEqualTo("Pedikür");
        assertThat(created.path("serviceId").asText()).isEqualTo(service.toString());
        assertThat(created.path("durationMinutes").asInt()).isEqualTo(60);
        assertThat(created.path("priceAmount").asText()).isEqualTo("45.00");
        assertThat(created.path("currency").asText()).isEqualTo("AZN");
        assertThat(Instant.parse(created.path("startsAt").asText())).isEqualTo(at);
        assertThat(Instant.parse(created.path("endsAt").asText())).isEqualTo(at.plus(Duration.ofMinutes(60)));
        assertThat(created.path("status").asText()).isEqualTo("scheduled");
        assertThat(created.path("source").asText()).isEqualTo("manual");
        assertThat(created.path("bookedName").isNull()).isTrue();
        assertThat(created.path("notes").isNull()).isTrue();
        assertThat(fetchBody(created.path("id").asText())).isEqualTo(created);
    }

    @Test
    void aPriceWithoutDecimalsGetsTwoAndSentValuesOverrideTheService() throws Exception {
        UUID service = service(business, "Pedikür", 60, "45.00");
        String head = "{\"client\":{\"name\":\"Aysel\"},\"serviceId\":\"" + service + "\",\"startsAt\":\"";

        JsonNode priced = appointment(create(head + slot(Duration.ofDays(3)) + "\",\"priceAmount\":\"40\"}"), 201);
        assertThat(priced.path("priceAmount").asText()).isEqualTo("40.00");
        assertThat(priced.path("serviceName").asText()).isEqualTo("Pedikür");

        JsonNode overridden = appointment(create(head + slot(Duration.ofDays(4)) + "\",\"serviceName\":\"Pedikür+\",\"durationMinutes\":90,\"priceAmount\":\"0\"}"), 201);
        assertThat(overridden.path("serviceName").asText()).isEqualTo("Pedikür+");
        assertThat(overridden.path("durationMinutes").asInt()).isEqualTo(90);
        assertThat(overridden.path("priceAmount").asText()).isEqualTo("0.00");
        assertThat(overridden.path("serviceId").asText()).isEqualTo(service.toString());
    }

    @Test
    void anInactiveServiceIsAcceptedAndADeletedOrUnknownOneIsNotFound() throws Exception {
        UUID inactive = service(business, "Eski", 30, "10.00", false, false);
        UUID deleted = service(business, "Silinmiş", 30, "10.00", true, true);
        String tail = "\"client\":{\"name\":\"Aysel\"},\"startsAt\":\"" + slot(Duration.ofDays(3)) + "\"}";

        assertThat(appointment(create("{\"serviceId\":\"" + inactive + "\"," + tail), 201).path("serviceName").asText()).isEqualTo("Eski");
        error(create("{\"serviceId\":\"" + deleted + "\"," + tail), 404, "SERVICE_NOT_FOUND");
        error(create("{\"serviceId\":\"" + UUID.randomUUID() + "\"," + tail), 404, "SERVICE_NOT_FOUND");
    }

    @Test
    void aCustomServiceIsSavedToTheServicesAndTheDefaultPriceIsZero() throws Exception {
        JsonNode created = appointment(create(body(slot(Duration.ofDays(3)))), 201);

        // FB-05: the custom service is saved to «Xidmətlər» and linked.
        assertThat(created.path("serviceId").asText()).isEqualTo(jdbc.queryForObject(
                "SELECT id::text FROM services WHERE business_id = ? AND name = 'Manikür' AND price_amount = 0", String.class, business));
        assertThat(created.path("priceAmount").asText()).isEqualTo("0.00");
        assertThat(created.path("client").path("name").asText()).isEqualTo("Aysel Məmmədova");
        assertThat(created.path("client").path("phoneNumber").asText()).isEqualTo("+994501112233");
    }

    @Test
    void aNewClientIsFoundByPhoneOrCreatedAndItsActivityIsRaised() throws Exception {
        UUID known = client(business, "Leyla Əliyeva", "+994551112233");
        jdbc.update("UPDATE clients SET last_activity_at = now() - interval '30 days' WHERE id = ?", known);
        String again = body(slot(Duration.ofDays(3))).replace("Aysel Məmmədova", "Başqa Ad").replace("+994501112233", "+994551112233");

        JsonNode linked = appointment(create(again), 201);
        JsonNode created = appointment(create(body(slot(Duration.ofDays(4)))), 201);
        JsonNode withoutPhone = appointment(create("{\"client\":{\"name\":\"Telefonsuz\"},\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\""
                + slot(Duration.ofDays(5)) + "\"}"), 201);

        assertThat(linked.path("client").path("id").asText()).isEqualTo(known.toString());
        assertThat(linked.path("client").path("name").asText()).isEqualTo("Leyla Əliyeva");
        assertThat(created.path("client").path("id").asText()).isNotEqualTo(known.toString());
        assertThat(withoutPhone.path("client").path("phoneNumber").isNull()).isTrue();
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isEqualTo(3);
        assertThat(count("SELECT count(*) FROM clients WHERE id = ? AND last_activity_at > now() - interval '1 minute'", known)).isEqualTo(1);
    }

    @Test
    void anExistingClientIdLinksTheClientAndRaisesItsActivity() throws Exception {
        UUID known = client(business, "Leyla", null);
        jdbc.update("UPDATE clients SET last_activity_at = now() - interval '30 days' WHERE id = ?", known);

        JsonNode created = appointment(create("{\"clientId\":\"" + known + "\",\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\""
                + slot(Duration.ofDays(3)) + "\"}"), 201);

        assertThat(created.path("client").path("id").asText()).isEqualTo(known.toString());
        assertThat(count("SELECT count(*) FROM clients WHERE id = ? AND last_activity_at > now() - interval '1 minute'", known)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isEqualTo(1);
    }

    @Test
    void anUnknownClientIdIsClientNotFound() throws Exception {
        error(create("{\"clientId\":\"" + UUID.randomUUID() + "\",\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\""
                + slot(Duration.ofDays(3)) + "\"}"), 404, "CLIENT_NOT_FOUND");
    }

    @Test
    void anOverlapIsRefusedWithTheConflictsUnlessAllowedOrCancelledOrTouching() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        JsonNode first = appointment(create(body(at)), 201);

        JsonNode conflict = error(create(body(at.plus(Duration.ofMinutes(30)))), 409, "APPOINTMENT_OVERLAP");
        assertThat(conflict.path("details").path("conflicts")).hasSize(1);
        assertThat(conflict.path("details").path("conflicts").get(0).path("id").asText()).isEqualTo(first.path("id").asText());
        assertThat(Instant.parse(conflict.path("details").path("conflicts").get(0).path("startsAt").asText())).isEqualTo(at);
        assertThat(Instant.parse(conflict.path("details").path("conflicts").get(0).path("endsAt").asText())).isEqualTo(at.plus(Duration.ofMinutes(60)));
        // «Touching» appointments do not overlap: [at, at+60) and [at+60, at+120).
        appointment(create(body(at.plus(Duration.ofMinutes(60)))), 201);
        appointment(create(body(at.minus(Duration.ofMinutes(60)))), 201);
        // The user confirmed: resend with allowOverlap.
        appointment(create(with(body(at.plus(Duration.ofMinutes(30))), "\"allowOverlap\":true")), 201);
        // A cancelled appointment does not block the slot.
        appointment(status(first.path("id").asText(), "cancelled"), 200);
        appointment(create(body(at.plus(Duration.ofMinutes(5))).replace("Aysel Məmmədova", "Başqa Ad").replace("+994501112233", "+994501112244")
                .replace("\"durationMinutes\":60", "\"durationMinutes\":5")), 201);
    }

    @Test
    void aFailedCreateLeavesNoClientBehind() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        appointment(create(body(at)), 201);
        int clients = count("SELECT count(*) FROM clients WHERE business_id = ?", business);

        error(create(body(at).replace("Aysel Məmmədova", "Yeni Müştəri").replace("+994501112233", "+994709998877")), 409, "APPOINTMENT_OVERLAP");

        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isEqualTo(clients);
        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'appointment.created'", business)).isEqualTo(1);
    }

    @Test
    void aDayOffABreakAndANonWorkingDayGiveNoWarning() throws Exception {
        LocalDate dayOff = LocalDate.now(TimeConfig.BUSINESS_ZONE).plusDays(10);
        LocalDate breakDay = dayOff.plusDays(1);
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (gen_random_uuid(), ?, ?, ?)", business, dayOff, dayOff);
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, ?, '09:00', '18:00')", business,
                breakDay.getDayOfWeek().getValue());
        jdbc.update("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (gen_random_uuid(), ?, ?, '13:00', '14:00')",
                business, breakDay.getDayOfWeek().getValue());
        LocalDate nonWorking = breakDay.plusDays(1);

        for (LocalDate day : List.of(dayOff, nonWorking)) {
            JsonNode created = appointment(create(body(day.atTime(11, 0).atZone(TimeConfig.BUSINESS_ZONE).toInstant())), 201);
            assertThat(created.fieldNames()).toIterable().doesNotContain("warning", "warnings", "conflicts");
        }
        appointment(create(body(breakDay.atTime(13, 0).atZone(TimeConfig.BUSINESS_ZONE).toInstant())), 201);
    }

    // ───────────── events ─────────────

    @Test
    void createAndStatusChangesWriteOneEventEachWithoutPersonalData() throws Exception {
        UUID user = jdbc.queryForObject("SELECT user_id FROM business_members WHERE business_id = ?", UUID.class, business);
        String id = appointment(create(with(body(slot(Duration.ofDays(-2))), "\"notes\":\"Qzxnotesmarker\"")), 201).path("id").asText();

        appointment(status(id, "completed"), 200);
        appointment(status(id, "completed"), 200);
        appointment(status(id, "no_show"), 200);

        List<Map<String, Object>> events = jdbc.queryForList("SELECT event_type, entity_id, actor_user_id, properties::text AS properties "
                + "FROM domain_events WHERE business_id = ? AND event_type LIKE 'appointment.%' ORDER BY occurred_at, event_type DESC", business);
        assertThat(events).hasSize(3);
        assertThat(events).extracting(e -> e.get("event_type")).containsExactlyInAnyOrder("appointment.created", "appointment.status_changed",
                "appointment.status_changed");
        assertThat(events).allSatisfy(e -> {
            assertThat(e.get("entity_id")).hasToString(id);
            assertThat(e.get("actor_user_id")).isEqualTo(user);
            assertThat((String) e.get("properties")).doesNotContain("Aysel", "Məmmədova", "994501112233", "501112233", "Qzxnotesmarker", "Manikür");
        });
        Map<String, Object> created = events.stream().filter(e -> e.get("event_type").equals("appointment.created")).findFirst().orElseThrow();
        assertThat(JSON.readTree((String) created.get("properties"))).isEqualTo(JSON.readTree("{\"source\":\"manual\",\"durationMinutes\":60}"));
        List<JsonNode> changes = events.stream().filter(e -> e.get("event_type").equals("appointment.status_changed"))
                .map(e -> parse((String) e.get("properties"))).toList();
        assertThat(changes).containsExactlyInAnyOrder(parse("{\"from\":\"scheduled\",\"to\":\"completed\",\"source\":\"manual\"}"),
                parse("{\"from\":\"completed\",\"to\":\"no_show\",\"source\":\"manual\"}"));
    }

    // ───────────── status ─────────────

    @Test
    void aScheduledAppointmentCanBeCancelledAnyTimeAndCancelledIsTerminal() throws Exception {
        String future = appointment(create(body(slot(Duration.ofDays(5)))), 201).path("id").asText();

        JsonNode cancelled = appointment(status(future, "cancelled"), 200);

        assertThat(cancelled.path("status").asText()).isEqualTo("cancelled");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ?::uuid AND cancelled_at IS NOT NULL AND status_changed_at IS NOT NULL", future)).isEqualTo(1);
        for (String to : List.of("scheduled", "completed", "no_show")) {
            JsonNode refused = error(status(future, to), 409, "INVALID_STATUS_TRANSITION");
            assertThat(refused.path("details").path("from").asText()).isEqualTo("cancelled");
            assertThat(refused.path("details").path("to").asText()).isEqualTo(to);
        }
        assertThat(appointment(status(future, "cancelled"), 200).path("status").asText()).isEqualTo("cancelled");
    }

    @Test
    void aPastAppointmentGoesScheduledCompletedScheduledAndCompletedNoShowCompleted() throws Exception {
        UUID known = client(business, "Leyla", null);
        jdbc.update("UPDATE clients SET last_activity_at = now() - interval '30 days' WHERE id = ?", known);
        UUID id = row(business, known, "scheduled", slot(Duration.ofDays(-3)), 60);

        assertThat(appointment(status(id, "completed"), 200).path("status").asText()).isEqualTo("completed");
        assertThat(count("SELECT count(*) FROM clients WHERE id = ? AND last_activity_at < now() - interval '2 days' "
                + "AND last_activity_at > now() - interval '4 days'", known)).isEqualTo(1);
        assertThat(appointment(status(id, "scheduled"), 200).path("status").asText()).isEqualTo("scheduled");
        appointment(status(id, "no_show"), 200);
        appointment(status(id, "completed"), 200);
        appointment(status(id, "no_show"), 200);
        appointment(status(id, "scheduled"), 200);
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status = 'scheduled' AND cancelled_at IS NULL "
                + "AND status_changed_at IS NOT NULL", id)).isEqualTo(1);
    }

    @Test
    void aFutureAppointmentCannotBeCompletedOrMarkedNoShow() throws Exception {
        String future = appointment(create(body(slot(Duration.ofDays(5)))), 201).path("id").asText();

        for (String to : List.of("completed", "no_show")) {
            JsonNode refused = error(status(future, to), 409, "INVALID_STATUS_TRANSITION");
            assertThat(refused.path("details").path("from").asText()).isEqualTo("scheduled");
            assertThat(refused.path("details").path("to").asText()).isEqualTo(to);
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ?::uuid AND status = 'scheduled' AND status_changed_at IS NULL", future)).isEqualTo(1);
    }

    @Test
    void theSameStatusIsOkWithoutChanges() throws Exception {
        UUID id = row(business, client(business, "Leyla", null), "scheduled", slot(Duration.ofDays(-3)), 60);

        JsonNode same = appointment(status(id, "scheduled"), 200);

        assertThat(same.path("status").asText()).isEqualTo("scheduled");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status_changed_at IS NULL", id)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ?", id)).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"{}", "{\"status\":null}", "{\"status\":\"done\"}", "{\"status\":\"COMPLETED\"}", "{\"status\":\"\"}", "{\"status\":[\"completed\"]}",
            "{\"status\":{}}", "[]", "", "{"})
    void aMissingOrUnknownStatusIs400(String body) throws Exception {
        UUID id = row(business, client(business, "Leyla", null), "scheduled", slot(Duration.ofDays(-3)), 60);

        error(statusRaw(id, body), 400, "VALIDATION_ERROR");
    }

    @Test
    void anUnknownAppointmentIsNotFoundForEveryEndpointAndABadIdIs400() throws Exception {
        UUID unknown = UUID.randomUUID();

        error(fetch(unknown), 404, "NOT_FOUND");
        error(edit(unknown, "{\"notes\":\"x\"}"), 404, "NOT_FOUND");
        error(status(unknown, "cancelled"), 404, "NOT_FOUND");
        error(fetch("not-a-uuid"), 400, "VALIDATION_ERROR");
    }

    // ───────────── edit ─────────────

    @Test
    void aScheduledAppointmentCanBeEditedAndTheSourceNeverChanges() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        String id = appointment(create(body(at)), 201).path("id").asText();
        UUID other = client(business, "Leyla", null);
        Instant moved = at.plus(Duration.ofDays(1));

        JsonNode edited = appointment(edit(id, "{\"clientId\":\"" + other + "\",\"serviceName\":\"Pedikür\",\"durationMinutes\":90,"
                + "\"priceAmount\":\"25.5\",\"startsAt\":\"" + moved + "\",\"notes\":\"yeni\",\"source\":\"online\",\"status\":\"completed\"}"), 200);

        assertThat(edited.path("id").asText()).isEqualTo(id);
        assertThat(edited.path("client").path("id").asText()).isEqualTo(other.toString());
        assertThat(edited.path("serviceName").asText()).isEqualTo("Pedikür");
        assertThat(edited.path("durationMinutes").asInt()).isEqualTo(90);
        assertThat(edited.path("priceAmount").asText()).isEqualTo("25.50");
        assertThat(Instant.parse(edited.path("startsAt").asText())).isEqualTo(moved);
        assertThat(Instant.parse(edited.path("endsAt").asText())).isEqualTo(moved.plus(Duration.ofMinutes(90)));
        assertThat(edited.path("notes").asText()).isEqualTo("yeni");
        assertThat(edited.path("source").asText()).isEqualTo("manual");
        assertThat(edited.path("status").asText()).isEqualTo("scheduled");
        assertThat(fetchBody(id)).isEqualTo(edited);
        // notes: null clears.
        assertThat(appointment(edit(id, "{\"notes\":null}"), 200).path("notes").isNull()).isTrue();
    }

    @Test
    void aNewServiceReappliesItsDefaultsForThePropertiesNotSentAndNullMakesItCustom() throws Exception {
        UUID service = service(business, "Pedikür", 45, "45.00");
        String id = appointment(create(body(slot(Duration.ofDays(3)))), 201).path("id").asText();

        JsonNode changed = appointment(edit(id, "{\"serviceId\":\"" + service + "\",\"priceAmount\":\"10\"}"), 200);
        assertThat(changed.path("serviceId").asText()).isEqualTo(service.toString());
        assertThat(changed.path("serviceName").asText()).isEqualTo("Pedikür");
        assertThat(changed.path("durationMinutes").asInt()).isEqualTo(45);
        assertThat(changed.path("priceAmount").asText()).isEqualTo("10.00");

        JsonNode custom = appointment(edit(id, "{\"serviceId\":null}"), 200);
        assertThat(custom.path("serviceId").isNull()).isTrue();
        assertThat(custom.path("serviceName").asText()).isEqualTo("Pedikür");
        assertThat(custom.path("priceAmount").asText()).isEqualTo("10.00");

        error(edit(id, "{\"serviceId\":\"" + UUID.randomUUID() + "\"}"), 404, "SERVICE_NOT_FOUND");
        error(edit(id, "{\"serviceId\":\"" + service(business, "Silinmiş", 30, "5.00", true, true) + "\"}"), 404, "SERVICE_NOT_FOUND");
    }

    @Test
    void onlyAScheduledAppointmentCanBeEdited() throws Exception {
        UUID owner = client(business, "Leyla", null);
        for (String state : List.of("completed", "no_show", "cancelled")) {
            UUID id = row(business, owner, state, slot(Duration.ofDays(-3)), 60);

            error(edit(id, "{\"notes\":\"x\"}"), 409, "APPOINTMENT_NOT_EDITABLE");
            assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND notes IS NULL", id)).isEqualTo(1);
        }
    }

    /** Tural 22.12 (AUD-02): the price of a completed appointment can be corrected, and only the price; totals follow. */
    @Test
    void theOnlyEditOfACompletedAppointmentIsItsPriceAndTheClientTotalsFollow() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID id = row(business, owner, "completed", slot(Duration.ofDays(-3)), 60);

        JsonNode edited = appointment(edit(id, "{\"priceAmount\":\"35\",\"allowOverlap\":false}"), 200);

        assertThat(edited.path("priceAmount").asText()).isEqualTo("35.00");
        assertThat(edited.path("status").asText()).isEqualTo("completed");
        JsonNode client = JSON.readTree(send(get("/v1/clients/" + owner), token).getResponse().getContentAsString());
        assertThat(client.path("visitsCount").asInt()).isEqualTo(1);
        assertThat(client.path("totalSpentAmount").asText()).isEqualTo("35.00");

        error(edit(id, "{\"priceAmount\":\"40.00\",\"notes\":\"x\"}"), 409, "APPOINTMENT_NOT_EDITABLE");
        error(edit(id, "{\"durationMinutes\":30}"), 409, "APPOINTMENT_NOT_EDITABLE");
        assertInvalid(edit(id, "{\"priceAmount\":\"10000.01\"}"), "priceAmount");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND price_amount = 35 AND notes IS NULL "
                + "AND duration_minutes = 60", id)).isEqualTo(1);
        for (String state : List.of("no_show", "cancelled")) {
            UUID other = row(business, owner, state, slot(Duration.ofDays(-4)), 60);
            error(edit(other, "{\"priceAmount\":\"35.00\"}"), 409, "APPOINTMENT_NOT_EDITABLE");
        }
    }

    @Test
    void completingMayCarryTheFinalPriceAndOtherStatusesMayNot() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID id = row(business, owner, "scheduled", slot(Duration.ofDays(-3)), 60);

        assertInvalid(statusRaw(id, "{\"status\":\"no_show\",\"priceAmount\":\"30.00\"}"), "priceAmount");
        assertInvalid(statusRaw(id, "{\"status\":\"completed\",\"priceAmount\":\"3,5\"}"), "priceAmount");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status = 'scheduled' AND price_amount = 20", id)).isEqualTo(1);

        JsonNode done = appointment(statusRaw(id, "{\"status\":\"completed\",\"priceAmount\":\"25.5\"}"), 200);
        assertThat(done.path("status").asText()).isEqualTo("completed");
        assertThat(done.path("priceAmount").asText()).isEqualTo("25.50");

        // Already completed: only the price changes, no second status event.
        JsonNode again = appointment(statusRaw(id, "{\"status\":\"completed\",\"priceAmount\":\"30\"}"), 200);
        assertThat(again.path("priceAmount").asText()).isEqualTo("30.00");
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ? AND event_type = 'appointment.status_changed'", id))
                .isEqualTo(1);
    }

    @Test
    void anEditChecksOverlapExceptItselfAndOnlyWhenTheTimeChanges() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        String first = appointment(create(body(at)), 201).path("id").asText();
        String second = appointment(create(body(at.plus(Duration.ofMinutes(120))).replace("Aysel Məmmədova", "Başqa Ad")
                .replace("+994501112233", "+994501112244")), 201).path("id").asText();

        // Moving by 5 minutes overlaps only itself.
        appointment(edit(first, "{\"startsAt\":\"" + at.plus(Duration.ofMinutes(5)) + "\"}"), 200);
        JsonNode conflict = error(edit(second, "{\"startsAt\":\"" + at.plus(Duration.ofMinutes(30)) + "\"}"), 409, "APPOINTMENT_OVERLAP");
        assertThat(conflict.path("details").path("conflicts").get(0).path("id").asText()).isEqualTo(first);
        error(edit(second, "{\"startsAt\":\"" + at.plus(Duration.ofMinutes(60)) + "\",\"durationMinutes\":30}"), 409, "APPOINTMENT_OVERLAP");
        assertThat(Instant.parse(appointment(fetch(second), 200).path("startsAt").asText())).isEqualTo(at.plus(Duration.ofMinutes(120)));
        // allowOverlap saves it; afterwards the notes can still be edited although the pair overlaps.
        appointment(edit(second, "{\"startsAt\":\"" + at.plus(Duration.ofMinutes(30)) + "\",\"allowOverlap\":true}"), 200);
        appointment(edit(second, "{\"notes\":\"yeni\"}"), 200);
        // A cancelled neighbour does not block.
        appointment(status(first, "cancelled"), 200);
        appointment(edit(second, "{\"startsAt\":\"" + at + "\"}"), 200);
    }

    @Test
    void anEditRejectsForeignAndUnknownClientsAndBadValues() throws Exception {
        String id = appointment(create(body(slot(Duration.ofDays(3)))), 201).path("id").asText();

        error(edit(id, "{\"clientId\":\"" + UUID.randomUUID() + "\"}"), 404, "CLIENT_NOT_FOUND");
        error(edit(id, "{\"clientId\":\"" + client(otherBusiness, "Yad", null) + "\"}"), 404, "CLIENT_NOT_FOUND");
        for (String bad : List.of("{}", "[]", "", "{\"clientId\":null}", "{\"serviceName\":null}", "{\"serviceName\":\" \"}", "{\"durationMinutes\":null}",
                "{\"durationMinutes\":7}", "{\"durationMinutes\":\"x\"}", "{\"priceAmount\":null}", "{\"priceAmount\":\"10000.5\"}", "{\"startsAt\":null}",
                "{\"startsAt\":\"2099-01-01T10:00:00Z\"}", "{\"startsAt\":\"" + slot(Duration.ofDays(3)).plusSeconds(60) + "\"}", "{\"notes\":\"" + "x".repeat(501) + "\"}",
                "{\"allowOverlap\":\"maybe\"}", "{\"clientId\":[\"a\"]}", "{\"serviceId\":\"x\"}")) {
            error(edit(id, bad), 400, "VALIDATION_ERROR");
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ?::uuid AND notes IS NULL AND duration_minutes = 60", id)).isEqualTo(1);
    }

    // ───────────── helpers ─────────────

    private JsonNode fetchBody(String id) throws Exception {
        return appointment(fetch(id), 200);
    }

    private static JsonNode parse(String json) {
        try {
            return JSON.readTree(json);
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }
}
