package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** Idrak (QA) AUD-02: free client names (inline client and PATCH) and the price of a completed appointment. */
class ClientNameAndPriceQaTest extends AppointmentsTestBase {

    static Stream<String> validNames() {
        return Stream.of("Aysel 2", "Leyla (salon)", "Nərmin 🌸", "Kamran 2", "👩\u200D👧", "a@b.az", "http://x.az",
                "a".repeat(59) + "🌸", "🌸".repeat(60));
    }

    /** JSON string literals: control and invisible characters are escaped. */
    static Stream<String> invalidNames() {
        return Stream.of("", "   ", "\\u00A0\\t", "A", "🌸", "a".repeat(61), "🌸".repeat(61), "Ay\\u0000sel", "Ay\\u0007sel",
                "Ay\\u0085sel", "Ay\\u007Fsel", "Ay\\u200Bsel", "Ay\\u202Esel", "Ay\\u2066sel", "Ay\\uFEFFsel");
    }

    @ParameterizedTest
    @MethodSource("validNames")
    void anyVisibleNameIsAcceptedInlineAndOnPatch(String name) throws Exception {
        assertThat(appointment(createWithClient(name), 201).path("client").path("name").asText()).isEqualTo(name);

        UUID id = client(business, "Leyla", null);
        MvcResult patched = patchName(id, name);
        assertThat(patched.getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo(name);
    }

    @ParameterizedTest
    @MethodSource("invalidNames")
    void anInvalidNameIsRejectedInlineAndOnPatch(String name) throws Exception {
        error(createWithClient(name), 400, "VALIDATION_ERROR");
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isZero();

        UUID id = client(business, "Leyla", null);
        assertInvalid(patchName(id, name), "name");
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("Leyla");
    }

    @ParameterizedTest
    @ValueSource(strings = {"\"clientId\":\"%s\"", "\"serviceId\":null", "\"serviceName\":\"X\"", "\"durationMinutes\":30",
            "\"startsAt\":\"%s\"", "\"notes\":null"})
    void thePriceWithAnyOtherFieldOfACompletedAppointmentIsNotEditable(String other) throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID id = row(business, owner, "completed", slot(Duration.ofDays(-3)), 60);
        String field = other.formatted(other.contains("startsAt") ? slot(Duration.ofDays(-2)) : owner);

        error(edit(id, "{\"priceAmount\":\"40.00\"," + field + "}"), 409, "APPOINTMENT_NOT_EDITABLE");
        assertThat(price(id)).isEqualTo("20.00");
    }

    @ParameterizedTest
    @ValueSource(strings = {"-1", "1.234", "10000.01", "abc", ""})
    void aBadPriceIsTheSameErrorOnCreateEditAndCompletion(String price) throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID completed = row(business, owner, "completed", slot(Duration.ofDays(-3)), 60);
        UUID scheduled = row(business, owner, "scheduled", slot(Duration.ofDays(-4)), 60);
        String property = "\"priceAmount\":\"" + price + "\"";

        JsonNode expected = fields(create(with(body(slot(Duration.ofDays(2))), property)));
        assertThat(fields(edit(completed, "{" + property + "}"))).isEqualTo(expected);
        assertThat(fields(statusRaw(scheduled, "{\"status\":\"completed\"," + property + "}"))).isEqualTo(expected);
        assertThat(price(completed)).isEqualTo("20.00");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status = 'scheduled' AND price_amount = 20", scheduled)).isEqualTo(1);
    }

    @ParameterizedTest
    @ValueSource(strings = {"no_show", "cancelled"})
    void aPriceWithAnotherStatusIsInvalid(String status) throws Exception {
        UUID id = row(business, client(business, "Leyla", null), "completed", slot(Duration.ofDays(-3)), 60);

        assertInvalid(statusRaw(id, "{\"status\":\"" + status + "\",\"priceAmount\":\"30.00\"}"), "priceAmount");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status = 'completed' AND price_amount = 20", id)).isEqualTo(1);
    }

    @Test
    void theClientTotalsFollowTheFinalPriceOfTheCompletionAndItsCorrection() throws Exception {
        UUID owner = client(business, "Leyla", null);
        row(business, owner, "completed", slot(Duration.ofDays(-5)), 60);
        UUID id = row(business, owner, "scheduled", slot(Duration.ofDays(-3)), 60);

        appointment(statusRaw(id, "{\"status\":\"completed\",\"priceAmount\":\"25.50\"}"), 200);
        assertTotals(owner, 2, "45.50");
        appointment(edit(id, "{\"priceAmount\":\"0\"}"), 200);
        assertTotals(owner, 2, "20.00");
    }

    /** FB-13b: undo restores the status and the price in one request; the client totals follow. */
    @Test
    void undoingACompletionRestoresThePriceAndTheClientTotals() throws Exception {
        UUID owner = client(business, "Leyla", null);
        Instant earlier = slot(Duration.ofDays(-5));
        row(business, owner, "completed", earlier, 60);
        UUID id = row(business, owner, "completed", slot(Duration.ofDays(-3)), 60);
        appointment(edit(id, "{\"priceAmount\":\"25.00\"}"), 200);
        assertTotals(owner, 2, "45.00");

        assertUndone(id, "completed");
        assertTotals(owner, 1, "20.00");
        JsonNode client = JSON.readTree(send(get("/v1/clients/" + owner), token).getResponse().getContentAsString());
        assertThat(Instant.parse(client.path("lastVisitAt").asText())).isEqualTo(earlier);
    }

    @Test
    void undoingANoShowMayCarryThePrice() throws Exception {
        UUID id = row(business, client(business, "Leyla", null), "no_show", slot(Duration.ofDays(-3)), 60);
        jdbc.update("UPDATE appointments SET price_amount = 25 WHERE id = ?", id);

        assertUndone(id, "no_show");
    }

    @Test
    void aPriceForAnAlreadyScheduledAppointmentChangesOnlyThePrice() throws Exception {
        UUID id = row(business, client(business, "Leyla", null), "scheduled", slot(Duration.ofDays(-3)), 60);

        JsonNode same = appointment(statusRaw(id, "{\"status\":\"scheduled\",\"priceAmount\":\"30.00\"}"), 200);

        assertThat(same.path("status").asText()).isEqualTo("scheduled");
        assertThat(same.path("priceAmount").asText()).isEqualTo("30.00");
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ?", id)).isZero();
    }

    @Test
    void aCancelledAppointmentCannotBeUndoneAndKeepsItsPrice() throws Exception {
        UUID id = row(business, client(business, "Leyla", null), "cancelled", slot(Duration.ofDays(-3)), 60);

        error(statusRaw(id, "{\"status\":\"scheduled\",\"priceAmount\":\"30.00\"}"), 409, "INVALID_STATUS_TRANSITION");
        assertThat(price(id)).isEqualTo("20.00");
    }

    /** A refused transition must not leave the new price behind. */
    @Test
    void aRefusedCompletionKeepsTheOldPrice() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID future = row(business, owner, "scheduled", slot(Duration.ofDays(3)), 60);
        UUID cancelled = row(business, owner, "cancelled", slot(Duration.ofDays(-3)), 60);
        for (UUID id : new UUID[] {future, cancelled}) {
            error(statusRaw(id, "{\"status\":\"completed\",\"priceAmount\":\"30.00\"}"), 409, "INVALID_STATUS_TRANSITION");
            assertThat(price(id)).isEqualTo("20.00");
        }
    }

    private MvcResult createWithClient(String name) throws Exception {
        return create("{\"client\":{\"name\":\"" + name + "\"},\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\""
                + slot(Duration.ofDays(2)) + "\"}");
    }

    private MvcResult patchName(UUID id, String name) throws Exception {
        return send(patch("/v1/clients/" + id).contentType(MediaType.APPLICATION_JSON).content("{\"name\":\"" + name + "\"}"), token);
    }

    private JsonNode fields(MvcResult result) throws Exception {
        return error(result, 400, "VALIDATION_ERROR").path("details").path("fields");
    }

    private void assertUndone(UUID id, String from) throws Exception {
        JsonNode undone = appointment(statusRaw(id, "{\"status\":\"scheduled\",\"priceAmount\":\"20.00\"}"), 200);
        assertThat(undone.path("status").asText()).isEqualTo("scheduled");
        assertThat(undone.path("priceAmount").asText()).isEqualTo("20.00");
        String properties = jdbc.queryForObject("SELECT properties::text FROM domain_events WHERE entity_id = ? "
                + "AND event_type = 'appointment.status_changed'", String.class, id);
        assertThat(JSON.readTree(properties)).isEqualTo(JSON.readTree("{\"from\":\"" + from + "\",\"to\":\"scheduled\",\"source\":\"manual\"}"));
    }

    private String price(UUID id) {
        return jdbc.queryForObject("SELECT price_amount::text FROM appointments WHERE id = ?", String.class, id);
    }

    private void assertTotals(UUID client, int visits, String spent) throws Exception {
        JsonNode json = JSON.readTree(send(get("/v1/clients/" + client), token).getResponse().getContentAsString());
        assertThat(json.path("visitsCount").asInt()).isEqualTo(visits);
        assertThat(json.path("totalSpentAmount").asText()).isEqualTo(spent);
    }
}
