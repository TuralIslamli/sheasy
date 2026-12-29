package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.config.TimeConfig;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/**
 * APPT-01 security AC: two masters on every endpoint. Master B owns a client, a service and a scheduled appointment; master A
 * (the caller of the helpers) must neither see nor change them, and every refusal leaves B's data as it was.
 */
class AppointmentsIsolationTest extends AppointmentsTestBase {

    private final Instant at = slot(Duration.ofDays(3));
    private UUID foreignClient;
    private UUID foreignService;
    private UUID foreignAppointment;

    private void foreignData() {
        foreignClient = client(otherBusiness, "Yad Müştəri", "+994709990000");
        foreignService = service(otherBusiness, "Yad xidmət", 60, "99.00");
        foreignAppointment = row(otherBusiness, foreignClient, "scheduled", at, 60);
    }

    private void assertForeignUntouched() {
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND business_id = ? AND status = 'scheduled' AND notes IS NULL "
                + "AND status_changed_at IS NULL AND client_id = ? AND service_name = 'Manikür'", foreignAppointment, otherBusiness, foreignClient)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", business)).isZero();
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ?", foreignAppointment)).isZero();
    }

    @Test
    void anotherMastersAppointmentIsNotFoundToRead() throws Exception {
        foreignData();

        error(fetch(foreignAppointment), 404, "NOT_FOUND");
        assertThat(appointment(send(get(URL + "/" + foreignAppointment), otherToken), 200)
                .path("id").asText()).isEqualTo(foreignAppointment.toString());
    }

    @Test
    void anotherMastersAppointmentIsNotFoundToEditAndStaysUnchanged() throws Exception {
        foreignData();

        error(edit(foreignAppointment, "{\"notes\":\"hijack\",\"serviceName\":\"X\"}"), 404, "NOT_FOUND");
        error(edit(foreignAppointment, "{\"clientId\":\"" + foreignClient + "\"}"), 404, "NOT_FOUND");
        assertForeignUntouched();
    }

    /** TECH-56: no client appears at either master, and the caller learns nothing about B's client with that phone. */
    @Test
    void aNewClientOnAnotherMastersAppointmentIsNotFoundAndCreatesNoClient() throws Exception {
        foreignData();

        error(edit(foreignAppointment, "{\"client\":{\"name\":\"Kamran\",\"phoneNumber\":\"+994501234567\"}}"), 404, "NOT_FOUND");
        assertForeignUntouched();
        assertThat(count("SELECT count(*) FROM clients WHERE business_id IN (?, ?)", business, otherBusiness)).isEqualTo(1);
    }

    @Test
    void anEditWithThePhoneOfAnotherMastersClientCreatesAnOwnClient() throws Exception {
        String own = appointment(create(body(slot(Duration.ofDays(4)))), 201).path("id").asText();
        foreignData();

        JsonNode edited = appointment(edit(own, "{\"client\":{\"name\":\"Kamran\",\"phoneNumber\":\"+994709990000\"}}"), 200);

        assertThat(edited.path("client").path("name").asText()).isEqualTo("Kamran");
        assertThat(edited.toString()).doesNotContain(foreignClient.toString(), "Yad Müştəri");
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ? AND phone_number = '+994709990000'", business)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM clients WHERE id = ? AND name = 'Yad Müştəri'", foreignClient)).isEqualTo(1);
    }

    @Test
    void anotherMastersAppointmentIsNotFoundToChangeStatusAndStaysUnchanged() throws Exception {
        UUID past = row(otherBusiness, client(otherBusiness, "Yad Ad", null), "scheduled", slot(Duration.ofDays(-3)), 60);

        error(status(past, "completed"), 404, "NOT_FOUND");
        error(status(past, "cancelled"), 404, "NOT_FOUND");
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status = 'scheduled' AND status_changed_at IS NULL AND cancelled_at IS NULL", past))
                .isEqualTo(1);
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ?", past)).isZero();
    }

    @Test
    void theListShowsOnlyTheCallersAppointments() throws Exception {
        foreignData();
        UUID own = row(business, client(business, "Öz Müştəri", null), "scheduled", at, 60);
        String from = at.atZone(TimeConfig.BUSINESS_ZONE).toLocalDate().toString();

        assertThat(ids(list(from, from))).containsExactly(own.toString());
        assertThat(ids(listAs(otherToken, from, from))).containsExactly(foreignAppointment.toString());
    }

    @Test
    void anotherMastersClientAndServiceAreNotFoundToCreate() throws Exception {
        foreignData();

        error(create("{\"clientId\":\"" + foreignClient + "\",\"serviceName\":\"X\",\"durationMinutes\":30,\"startsAt\":\"" + slot(Duration.ofDays(4)) + "\"}"),
                404, "CLIENT_NOT_FOUND");
        error(create("{\"client\":{\"name\":\"Aysel\"},\"serviceId\":\"" + foreignService + "\",\"startsAt\":\"" + slot(Duration.ofDays(4)) + "\"}"),
                404, "SERVICE_NOT_FOUND");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", business)).isZero();
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isZero();
    }

    @Test
    void anotherMastersClientAndServiceAreNotFoundToEdit() throws Exception {
        String own = appointment(create(body(slot(Duration.ofDays(4)))), 201).path("id").asText();
        foreignData();

        error(edit(own, "{\"clientId\":\"" + foreignClient + "\"}"), 404, "CLIENT_NOT_FOUND");
        error(edit(own, "{\"serviceId\":\"" + foreignService + "\"}"), 404, "SERVICE_NOT_FOUND");
        JsonNode unchanged = appointment(fetch(own), 200);
        assertThat(unchanged.path("serviceName").asText()).isEqualTo("Manikür");
        assertThat(unchanged.path("client").path("name").asText()).isEqualTo("Aysel Məmmədova");
    }

    @Test
    void anotherMastersAppointmentsDoNotCauseOverlapAndTheConflictsAreOnlyTheCallers() throws Exception {
        foreignData();

        JsonNode own = appointment(create(body(at)), 201);
        JsonNode conflict = error(create(body(at.plus(Duration.ofMinutes(30)))), 409, "APPOINTMENT_OVERLAP");

        assertThat(conflict.path("details").path("conflicts")).hasSize(1);
        assertThat(conflict.path("details").path("conflicts").get(0).path("id").asText()).isEqualTo(own.path("id").asText());
    }

    @Test
    void theBusinessComesFromTheTokenNotFromTheBody() throws Exception {
        JsonNode created = appointment(create(with(body(slot(Duration.ofDays(4))), "\"businessId\":\"" + otherBusiness + "\"")), 201);

        assertThat(count("SELECT count(*) FROM appointments WHERE id = ?::uuid AND business_id = ?", created.path("id").asText(), business)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", otherBusiness)).isZero();
    }

    @Test
    void theSamePhoneInTwoBusinessesIsTwoClients() throws Exception {
        UUID foreign = client(otherBusiness, "Yad Ad", "+994501112233");

        JsonNode created = appointment(create(body(slot(Duration.ofDays(4)))), 201);

        assertThat(created.path("client").path("id").asText()).isNotEqualTo(foreign.toString());
        assertThat(created.path("client").path("name").asText()).isEqualTo("Aysel Məmmədova");
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ? AND name = 'Yad Ad'", otherBusiness)).isEqualTo(1);
    }

    @Test
    void everyEndpointNeedsAToken() throws Exception {
        UUID id = UUID.randomUUID();
        var read = get(URL + "/" + id);
        var range = get(URL).param("from", "2026-12-01").param("to", "2026-12-01");
        var create = post(URL).contentType("application/json").content(body(at));
        var edit = patch(URL + "/" + id).contentType("application/json").content("{\"notes\":\"x\"}");
        var status = post(URL + "/" + id + "/status").contentType("application/json")
                .content("{\"status\":\"cancelled\"}");

        for (var request : List.of(read, range, create, edit, status)) {
            error(mvc.perform(request).andReturn(), 401, "UNAUTHORIZED");
        }
    }
}
