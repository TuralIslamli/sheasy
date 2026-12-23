package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.test.web.servlet.MvcResult;

/** TECH-56: {@code client} in {@code PATCH /v1/appointments/{id}} replaces the client of a scheduled appointment. */
class AppointmentsEditNewClientTest extends AppointmentsTestBase {

    private static final String KAMRAN = "{\"client\":{\"name\":\"Kamran\"}}";
    private static final String KAMRAN_PHONE = "{\"client\":{\"name\":\"Kamran\",\"phoneNumber\":\"+994501234567\"}}";

    private final Instant at = slot(Duration.ofDays(3));
    private UUID aysel;
    private UUID id;

    @BeforeEach
    void appointmentOfAysel() {
        aysel = client(business, "Aysel", "+994501112233");
        jdbc.update("UPDATE clients SET notes = 'qeyd', last_activity_at = now() - interval '10 days' WHERE id = ?", aysel);
        id = row(business, aysel, "scheduled", at, 60);
    }

    private int clients() {
        return count("SELECT count(*) FROM clients WHERE business_id = ?", business);
    }

    private Instant lastActivity(UUID client) {
        return jdbc.queryForObject("SELECT last_activity_at FROM clients WHERE id = ?", Timestamp.class, client).toInstant();
    }

    private String clientOf(UUID appointment) {
        return jdbc.queryForObject("SELECT client_id::text FROM appointments WHERE id = ?", String.class, appointment);
    }

    private static UUID clientId(JsonNode appointment) {
        return UUID.fromString(appointment.path("client").path("id").asText());
    }

    private JsonNode clientCard(UUID client) throws Exception {
        MvcResult result = send(get("/v1/clients/" + client), token);
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return JSON.readTree(result.getResponse().getContentAsString());
    }

    private String history(UUID client) throws Exception {
        return send(get("/v1/clients/" + client + "/appointments"), token).getResponse().getContentAsString();
    }

    /** {@code 400} with exactly these {@code field:code} pairs; nothing is stored. */
    private void assertRefused(String body, String... expected) throws Exception {
        List<String> fields = new ArrayList<>();
        error(edit(id, body), 400, "VALIDATION_ERROR").path("details").path("fields")
                .forEach(f -> fields.add(f.path("field").asText() + ":" + f.path("code").asText()));
        assertThat(fields).as(body).containsExactlyInAnyOrder(expected);
        assertNothingChanged();
    }

    private void assertNothingChanged() {
        assertThat(clients()).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND client_id = ? AND starts_at = ? AND duration_minutes = 60 "
                + "AND price_amount = 20", id, aysel, Timestamp.from(at))).isEqualTo(1);
    }

    // ───────────── validation ─────────────

    @Test
    void anInvalidClientIsRefusedWithEveryErrorOfTheBody() throws Exception {
        assertRefused("{\"clientId\":\"" + aysel + "\",\"client\":{\"name\":\"Kamran\"}}", "client:format");
        assertRefused("{\"client\":null}", "client:required");
        assertRefused("{\"clientId\":null}", "clientId:required");
        assertRefused("{\"clientId\":null,\"client\":{\"name\":\"Kamran\"}}", "clientId:required");
        assertRefused("{\"client\":{}}", "client.name:required");
        assertRefused("{\"client\":{\"name\":\"A\"}}", "client.name:too_short");
        assertRefused("{\"client\":{\"name\":\"" + "a".repeat(61) + "\"}}", "client.name:too_long");
        assertRefused("{\"client\":{\"name\":\"Kam\\u200Bran\"}}", "client.name:format");
        assertRefused("{\"client\":{\"name\":\"Kamran\",\"phoneNumber\":\"0501234567\"}}", "client.phoneNumber:pattern");
        assertRefused("{\"client\":{\"name\":\"A\"},\"durationMinutes\":7}", "client.name:too_short", "durationMinutes:format");
    }

    // ───────────── the new client ─────────────

    @Test
    void aNewPhoneCreatesAClientAndLeavesTheRestOfTheAppointment() throws Exception {
        jdbc.update("UPDATE appointments SET source = 'online', booked_name = 'Aysel M', notes = 'saç' WHERE id = ?", id);
        JsonNode before = appointment(fetch(id), 200);
        Instant start = Instant.now();

        JsonNode after = appointment(edit(id, KAMRAN_PHONE), 200);

        assertThat(after.path("client").path("name").asText()).isEqualTo("Kamran");
        assertThat(after.path("client").path("phoneNumber").asText()).isEqualTo("+994501234567");
        assertThat(clients()).isEqualTo(2);
        for (String field : List.of("startsAt", "endsAt", "serviceId", "serviceName", "durationMinutes", "priceAmount", "notes", "source",
                "status", "bookedName")) {
            assertThat(after.path(field)).as(field).isEqualTo(before.path(field));
        }
        assertThat(lastActivity(clientId(after))).isAfterOrEqualTo(start.minusSeconds(1));
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ?", id)).isZero();
    }

    @Test
    void thePhoneOfAnExistingClientLinksThatClientUnchanged() throws Exception {
        UUID leyla = client(business, "Leyla", "+994501234567");
        jdbc.update("UPDATE clients SET last_activity_at = now() - interval '5 days' WHERE id = ?", leyla);
        Instant leylaActivity = lastActivity(leyla);
        Instant ayselActivity = lastActivity(aysel);

        JsonNode edited = appointment(edit(id, KAMRAN_PHONE), 200);

        assertThat(clientId(edited)).isEqualTo(leyla);
        assertThat(edited.path("client").path("name").asText()).isEqualTo("Leyla");
        assertThat(clients()).isEqualTo(2);
        assertThat(lastActivity(leyla)).isEqualTo(leylaActivity);
        assertThat(lastActivity(aysel)).isEqualTo(ayselActivity);
    }

    @Test
    void thePhoneOfTheCurrentClientKeepsItAndItsName() throws Exception {
        JsonNode edited = appointment(edit(id, KAMRAN_PHONE.replace("+994501234567", "+994501112233")), 200);

        assertThat(clientId(edited)).isEqualTo(aysel);
        assertThat(edited.path("client").path("name").asText()).isEqualTo("Aysel");
        assertThat(clients()).isEqualTo(1);
    }

    /** Rule 5: the same request again (a lost response) keeps the client. */
    @ParameterizedTest
    @ValueSource(strings = {KAMRAN, KAMRAN_PHONE})
    void theSameEditTwiceCreatesOneClient(String body) throws Exception {
        UUID first = clientId(appointment(edit(id, body), 200));
        JsonNode second = appointment(edit(id, with(body, "\"notes\":\"yeni\"")), 200);

        assertThat(clientId(second)).isEqualTo(first);
        assertThat(second.path("notes").asText()).isEqualTo("yeni");
        assertThat(clients()).isEqualTo(2);
    }

    @Test
    void theRepeatComparesNormalizedNamesWithCase() throws Exception {
        JsonNode created = appointment(edit(id, KAMRAN), 200);
        assertThat(created.path("client").path("phoneNumber").isNull()).isTrue();

        assertThat(clientId(appointment(edit(id, "{\"client\":{\"name\":\"Kamran  \",\"phoneNumber\":null}}"), 200))).isEqualTo(clientId(created));
        assertThat(clients()).isEqualTo(2);
        assertThat(clientId(appointment(edit(id, "{\"client\":{\"name\":\"kamran\"}}"), 200))).isNotEqualTo(clientId(created));
        assertThat(clients()).isEqualTo(3);
    }

    @Test
    void theNameOfACurrentClientWithAPhoneIsANewClient() throws Exception {
        JsonNode edited = appointment(edit(id, "{\"client\":{\"name\":\"Aysel\"}}"), 200);

        assertThat(clientId(edited)).isNotEqualTo(aysel);
        assertThat(edited.path("client").path("phoneNumber").isNull()).isTrue();
        assertThat(clients()).isEqualTo(2);
    }

    @Test
    void theAppointmentMovesFromTheHistoryOfThePreviousClientToTheNewOne() throws Exception {
        UUID past = row(business, aysel, "completed", slot(Duration.ofDays(-3)), 60);
        UUID later = row(business, aysel, "scheduled", at.plus(Duration.ofDays(1)), 60);
        JsonNode before = clientCard(aysel);
        assertThat(Instant.parse(before.path("nextAppointmentAt").asText())).isEqualTo(at);

        UUID kamran = clientId(appointment(edit(id, KAMRAN_PHONE), 200));

        JsonNode previous = clientCard(aysel);
        for (String field : List.of("name", "phoneNumber", "notes", "visitsCount", "lastVisitAt", "totalSpentAmount")) {
            assertThat(previous.path(field)).as(field).isEqualTo(before.path(field));
        }
        assertThat(previous.path("visitsCount").asInt()).isEqualTo(1);
        assertThat(Instant.parse(previous.path("nextAppointmentAt").asText())).isEqualTo(at.plus(Duration.ofDays(1)));
        assertThat(Instant.parse(clientCard(kamran).path("nextAppointmentAt").asText())).isEqualTo(at);
        assertThat(history(aysel)).contains(past.toString(), later.toString()).doesNotContain(id.toString());
        assertThat(history(kamran)).contains(id.toString());
    }

    @Test
    void theVisitCompletedAfterTheReplacementBelongsToTheNewClient() throws Exception {
        UUID past = row(business, aysel, "scheduled", slot(Duration.ofDays(-1)), 60);
        UUID kamran = clientId(appointment(edit(past, KAMRAN), 200));

        appointment(status(past, "completed"), 200);

        assertThat(clientCard(kamran).path("visitsCount").asInt()).isEqualTo(1);
        assertThat(clientCard(kamran).path("totalSpentAmount").asText()).isEqualTo("20.00");
        assertThat(clientCard(aysel).path("visitsCount").asInt()).isZero();
        assertThat(clientCard(aysel).path("totalSpentAmount").asText()).isEqualTo("0.00");
    }

    // ───────────── refusals leave no client ─────────────

    @Test
    void onlyAChangedTimeIsCheckedForOverlapAndARefusalCreatesNoClient() throws Exception {
        Instant taken = at.plus(Duration.ofHours(5));
        row(business, aysel, "scheduled", taken, 60);
        String move = with(KAMRAN, "\"startsAt\":\"" + taken + "\"");

        error(edit(id, move), 409, "APPOINTMENT_OVERLAP");
        assertNothingChanged();

        UUID kamran = clientId(appointment(edit(id, with(move, "\"allowOverlap\":true")), 200));
        assertThat(clients()).isEqualTo(2);
        // Saved over another appointment: replacing only the client asks nothing.
        assertThat(clientId(appointment(edit(id, KAMRAN_PHONE), 200))).isNotEqualTo(kamran);
    }

    @ParameterizedTest
    @ValueSource(strings = {"completed", "no_show", "cancelled"})
    void theClientOfAnAppointmentThatIsNotScheduledCannotBeReplaced(String status) throws Exception {
        UUID closed = row(business, aysel, status, slot(Duration.ofDays(-1)), 60);

        error(edit(closed, KAMRAN), 409, "APPOINTMENT_NOT_EDITABLE");
        error(edit(closed, with(KAMRAN, "\"priceAmount\":\"35\"")), 409, "APPOINTMENT_NOT_EDITABLE");

        assertThat(clients()).isEqualTo(1);
        assertThat(clientOf(closed)).isEqualTo(aysel.toString());
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND price_amount = 20", closed)).isEqualTo(1);
        if (status.equals("completed")) {
            assertThat(appointment(edit(closed, "{\"priceAmount\":\"35\"}"), 200).path("priceAmount").asText()).isEqualTo("35.00");
        }
    }

    @Test
    void aForeignServiceIsNotFoundAndCreatesNoClient() throws Exception {
        UUID foreign = service(otherBusiness, "Pedikür", 30, "10.00");

        error(edit(id, with(KAMRAN, "\"serviceId\":\"" + foreign + "\"")), 404, "SERVICE_NOT_FOUND");
        assertNothingChanged();
    }
}
