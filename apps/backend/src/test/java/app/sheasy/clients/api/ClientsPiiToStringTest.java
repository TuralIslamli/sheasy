package app.sheasy.clients.api;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.appointments.api.AppointmentPageResponse;
import app.sheasy.appointments.api.AppointmentResponse;
import app.sheasy.clients.AppointmentView;
import app.sheasy.clients.ClientChanges;
import app.sheasy.clients.ClientView;
import app.sheasy.clients.Paged;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** Objects that carry a client's name, phone or notes never print them through {@code toString()} (SECURITY.md, marker test). */
class ClientsPiiToStringTest {

    private static final String NAME = "Qzxnamemarker";
    private static final String PHONE = "+994557771234";
    private static final String PHONE_DIGITS = "557771234";
    private static final String NOTES = "Qzxnotesmarker";
    private static final Instant NOW = Instant.parse("2026-12-02T08:00:00Z");

    private static final ClientView CLIENT = new ClientView(UUID.randomUUID(), NAME + " Əliyeva", PHONE, NOTES, 2, NOW, NOW,
            new BigDecimal("75.00"), NOW, NOW);
    private static final AppointmentView APPOINTMENT = new AppointmentView(UUID.randomUUID(), UUID.randomUUID(), NAME, PHONE, null,
            "Manikür", 60, new BigDecimal("30.00"), NOW, NOW, "completed", "manual", NAME + " booked", NOTES, NOW, NOW, false);

    private static void assertNoPii(Object value) {
        assertThat(value.toString()).doesNotContain(NAME, PHONE, PHONE_DIGITS, NOTES);
    }

    @Test
    void viewsAndChanges() {
        assertNoPii(CLIENT);
        assertNoPii(APPOINTMENT);
        assertNoPii(new ClientChanges(NAME, true, PHONE, true, NOTES));
        assertNoPii(new Paged<>(List.of(CLIENT), 0, 20, 1));
    }

    @Test
    void request() {
        UpdateClientRequest request = new UpdateClientRequest();
        request.setName(NAME);
        request.setPhoneNumber(PHONE);
        request.setNotes(NOTES);
        assertThat(request.getName()).isEqualTo(NAME); // the marker really is inside the object
        assertNoPii(request);
    }

    @Test
    void responsesAndPages() {
        ClientResponse client = ClientResponse.of(CLIENT);
        assertThat(client.name()).contains(NAME);
        assertNoPii(client);
        AppointmentResponse appointment = AppointmentResponse.of(APPOINTMENT);
        assertThat(appointment.client().name()).isEqualTo(NAME);
        assertNoPii(appointment);
        assertNoPii(appointment.client());
        assertNoPii(ClientPageResponse.of(new Paged<>(List.of(CLIENT), 0, 20, 1)));
        assertNoPii(AppointmentPageResponse.of(new Paged<>(List.of(APPOINTMENT), 0, 20, 1)));
    }
}
