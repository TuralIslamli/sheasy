package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;

/**
 * APPT-01 AC Security (SECURITY.md): the client's name and phone and the notes are not logged, also not by the access log,
 * on success and on every error path (validation, not found, overlap, status conflict).
 */
@ExtendWith(OutputCaptureExtension.class)
class AppointmentsLoggingTest extends AppointmentsTestBase {

    private static final String NAME_MARKER = "Qzxnamemarker";
    private static final String NOTES_MARKER = "Qzxnotesmarker";
    private static final String PHONE = "+994557771234";

    private String payload(Instant at, String notes) {
        return "{\"client\":{\"name\":\"Aysel " + NAME_MARKER + "\",\"phoneNumber\":\"" + PHONE + "\"},\"serviceName\":\"Manikür\","
                + "\"durationMinutes\":60,\"notes\":\"" + notes + "\",\"startsAt\":\"" + at + "\"}";
    }

    @Test
    void namesPhonesAndNotesAreNotLoggedOnAnyPath(CapturedOutput output) throws Exception {
        Instant at = slot(Duration.ofDays(3));
        String id = appointment(create(payload(at, NOTES_MARKER)), 201).path("id").asText();
        UUID past = row(business, client(business, "Öz " + NAME_MARKER, "+994709990000"), "completed", slot(Duration.ofDays(-3)), 30);

        create(payload(at.plus(Duration.ofMinutes(30)), NOTES_MARKER)); // 409 overlap
        create(payload(at.plus(Duration.ofDays(1)), NOTES_MARKER + "x".repeat(501))); // 400, notes too long
        create(payload(at.plus(Duration.ofDays(1)), NOTES_MARKER).replace(PHONE, "+99455777123")); // 400, bad phone
        create(payload(at.plus(Duration.ofDays(1)), NOTES_MARKER).replace("\"startsAt\"", "\"startsAt\":[\"" + NOTES_MARKER + "\"],\"x\"")); // 400, wrong type
        create("{\"client\":{\"name\":\"" + NAME_MARKER + "\"},\"notes\":\"" + NOTES_MARKER + "\""); // 400, malformed
        edit(id, "{\"notes\":\"" + NOTES_MARKER + " changed\",\"serviceName\":\"" + NAME_MARKER + "\"}");
        edit(id, "{\"notes\":\"" + NOTES_MARKER + "\",\"durationMinutes\":7}");
        edit(past, "{\"notes\":\"" + NOTES_MARKER + "\"}"); // 409 not editable
        // TECH-56: the client of an edit, on 200, 400, 409 and 404.
        String newClient = "{\"client\":{\"name\":\"" + NAME_MARKER + "\",\"phoneNumber\":\"+994557771235\"}}";
        appointment(edit(id, newClient), 200);
        error(edit(id, newClient.replace("+994557771235", "+99455777123")), 400, "VALIDATION_ERROR");
        error(edit(id, newClient.replace(NAME_MARKER, NAME_MARKER + "x".repeat(60))), 400, "VALIDATION_ERROR");
        error(edit(past, newClient), 409, "APPOINTMENT_NOT_EDITABLE");
        error(edit(UUID.randomUUID(), newClient), 404, "NOT_FOUND");
        edit(UUID.randomUUID(), "{\"notes\":\"" + NOTES_MARKER + "\"}"); // 404
        status(past, "scheduled");
        status(id, "completed"); // 409
        fetch(id);
        list(at.toString().substring(0, 10), at.toString().substring(0, 10));
        send(get(URL).param("from", "2026-12-01").param("to", "2026-12-01").param("status", NAME_MARKER), token);

        assertThat(output.getOut()).contains("\"path\":\"/v1/appointments\"").contains("\"path\":\"/v1/appointments/" + id + "\"")
                .doesNotContain(NAME_MARKER).doesNotContain(NOTES_MARKER).doesNotContain(PHONE).doesNotContain("55777123")
                .doesNotContain("709990000").doesNotContain("Aysel");
        assertThat(output.getErr()).doesNotContain(NAME_MARKER).doesNotContain(NOTES_MARKER).doesNotContain(PHONE).doesNotContain("55777123");
    }

    @Test
    void aSavedCustomServiceNameIsNotLogged(CapturedOutput output) throws Exception {
        String payload = payload(slot(Duration.ofDays(3)), "x").replace("Manikür", NAME_MARKER + "Service");

        appointment(create(payload), 201);

        assertThat(count("SELECT count(*) FROM services WHERE business_id = ?", business)).isEqualTo(1);
        assertThat(output.getOut()).doesNotContain(NAME_MARKER);
        assertThat(output.getErr()).doesNotContain(NAME_MARKER);
    }
}
