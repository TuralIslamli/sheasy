package app.sheasy.appointments.api;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.appointments.AppointmentChanges;
import app.sheasy.appointments.NewAppointment;
import app.sheasy.clients.AppointmentView;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** Objects that carry a client's name, phone or notes never print them through {@code toString()} (SECURITY.md, marker test). */
class AppointmentsPiiToStringTest {

    private static final String NAME = "Qzxnamemarker";
    private static final String PHONE = "+994557771234";
    private static final String PHONE_DIGITS = "557771234";
    private static final String NOTES = "Qzxnotesmarker";
    private static final Instant NOW = Instant.parse("2026-12-02T08:00:00Z");
    private static final Instant SOON = NOW.plusSeconds(3600);

    private static void assertNoPii(Object value) {
        assertThat(value.toString()).doesNotContain(NAME, PHONE, PHONE_DIGITS, NOTES);
    }

    @Test
    void commands() {
        NewAppointment created = new NewAppointment(null, NAME, PHONE, null, "Manikür", 60, new BigDecimal("30.00"), SOON, NOTES, false);
        AppointmentChanges changes = new AppointmentChanges(null, NAME, PHONE, true, null, "Manikür", 60, null, SOON, true, NOTES, false);

        assertThat(created.clientName()).isEqualTo(NAME); // the marker really is inside the object
        assertThat(changes.clientName()).isEqualTo(NAME);
        assertThat(changes.notes()).isEqualTo(NOTES);
        assertNoPii(created);
        assertNoPii(changes);
    }

    @Test
    void createRequestAndItsClient() {
        CreateAppointmentRequest.NewClientInput client = new CreateAppointmentRequest.NewClientInput();
        client.setName(NAME);
        client.setPhoneNumber(PHONE);
        CreateAppointmentRequest request = new CreateAppointmentRequest();
        request.setClient(client);
        request.setNotes(NOTES);
        request.setServiceName("Manikür");
        request.setDurationMinutes(60);
        request.setStartsAt(OffsetDateTime.parse("2026-12-05T10:00:00Z"));

        assertThat(request.getNotes()).isEqualTo(NOTES);
        assertNoPii(client);
        assertNoPii(request);
        assertNoPii(request.toNew(NOW));
    }

    @Test
    void updateRequest() {
        CreateAppointmentRequest.NewClientInput client = new CreateAppointmentRequest.NewClientInput();
        client.setName(NAME);
        client.setPhoneNumber(PHONE);
        UpdateAppointmentRequest request = new UpdateAppointmentRequest();
        request.setClient(client);
        request.setNotes(NOTES);

        assertThat(request.getNotes()).isEqualTo(NOTES);
        assertNoPii(request);
        assertThat(request.toChanges(NOW).clientPhone()).isEqualTo(PHONE);
        assertNoPii(request.toChanges(NOW));
    }

    @Test
    void responses() {
        AppointmentView view = new AppointmentView(UUID.randomUUID(), UUID.randomUUID(), NAME, PHONE, null, "Manikür", 60,
                new BigDecimal("30.00"), SOON, SOON.plusSeconds(3600), "scheduled", "manual", null, NOTES, NOW, NOW, false);
        AppointmentResponse response = AppointmentResponse.of(view);

        assertThat(response.client().name()).isEqualTo(NAME);
        assertThat(response.notes()).isEqualTo(NOTES);
        assertNoPii(view);
        assertNoPii(response);
        assertNoPii(response.client());
        assertNoPii(AppointmentListResponse.of(List.of(view)));
    }
}
