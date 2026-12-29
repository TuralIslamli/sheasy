package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** TECH-44: at most 2000 scheduled future appointments per master; the 2001st is {@code 422 APPOINTMENT_LIMIT}. */
class AppointmentsFutureLimitTest extends AppointmentsTestBase {

    UUID client;

    @BeforeEach
    void data() {
        client = client(business, "Aysel", null);
        // Not counted: a cancelled future row and a past scheduled row.
        row(business, client, "cancelled", slot(Duration.ofDays(30)), 60);
        row(business, client, "scheduled", slot(Duration.ofDays(-2)), 60);
    }

    /** {@code n} scheduled 5-minute appointments every 10 minutes from now + 1 day (inside the 365-day horizon). */
    void future(UUID owner, int n) {
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, starts_at, "
                + "ends_at, status, source) SELECT gen_random_uuid(), ?, ?, 'X', 5, 0, ?::timestamptz + i * interval '10 minutes', "
                + "?::timestamptz + i * interval '10 minutes' + interval '5 minutes', 'scheduled', 'manual' FROM generate_series(0, ? - 1) i",
                owner, client(owner, "Cavid", null), Timestamp.from(slot(Duration.ofDays(1))), Timestamp.from(slot(Duration.ofDays(1))), n);
    }

    /** A free future slot after the seeded block (2000 × 10 min ≈ 14 days). */
    static Instant free(int day) {
        return slot(Duration.ofDays(20 + day));
    }

    @Test
    void the2000thFutureAppointmentIsCreatedAndThe2001stIsRejected() throws Exception {
        future(business, AppointmentService.FUTURE_LIMIT - 1);

        appointment(create(body(free(0))), 201);
        JsonNode json = error(create(body(free(1))), 422, "APPOINTMENT_LIMIT");
        assertThat(json.has("details") && !json.path("details").isNull()).isFalse();
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ? AND status = 'scheduled' AND starts_at > now()",
                business)).isEqualTo(AppointmentService.FUTURE_LIMIT);

        // A past appointment adds nothing to the future and is still created; another master is not affected.
        appointment(create(body(slot(Duration.ofDays(-3)))), 201);
        appointment(create(otherToken, body(free(1))), 201);
    }

    @Test
    void atTheLimitAPastAppointmentCannotBeMovedIntoTheFutureButFutureOnesStayEditable() throws Exception {
        future(business, AppointmentService.FUTURE_LIMIT);
        UUID past = row(business, client, "scheduled", slot(Duration.ofDays(-1)), 60);
        String someFuture = jdbc.queryForObject("SELECT id::text FROM appointments WHERE business_id = ? AND status = 'scheduled' "
                + "AND starts_at > now() LIMIT 1", String.class, business);

        error(edit(past, "{\"startsAt\":\"" + free(3) + "\"}"), 422, "APPOINTMENT_LIMIT");
        error(edit(past, "{\"startsAt\":\"" + free(3) + "\",\"client\":{\"name\":\"Kamran\"}}"), 422, "APPOINTMENT_LIMIT");
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ? AND name = 'Kamran'", business)).isZero(); // TECH-56
        appointment(edit(past, "{\"startsAt\":\"" + slot(Duration.ofDays(-3)) + "\"}"), 200);
        appointment(edit(someFuture, "{\"startsAt\":\"" + free(4) + "\",\"notes\":\"ok\"}"), 200);
    }

    @Test
    void oneBelowTheLimitAPastAppointmentCanBeMovedIntoTheFuture() throws Exception {
        future(business, AppointmentService.FUTURE_LIMIT - 1);
        UUID past = row(business, client, "scheduled", slot(Duration.ofDays(-1)), 60);

        appointment(edit(past, "{\"startsAt\":\"" + free(3) + "\"}"), 200);
    }

    /** TECH-51: at the cap, another master's {@code serviceId} or {@code clientId} is still {@code 404}, not {@code 422}. */
    @Test
    void atTheLimitAForeignServiceOrClientIsNotFoundBeforeTheLimit() throws Exception {
        future(business, AppointmentService.FUTURE_LIMIT);
        UUID foreignService = service(otherBusiness, "Pedikür", 30, "10.00");
        UUID foreignClient = client(otherBusiness, "Nərmin", null);
        UUID past = row(business, client, "scheduled", slot(Duration.ofDays(-1)), 60);

        error(create(with(body(free(0)), "\"serviceId\":\"" + foreignService + "\"")), 404, "SERVICE_NOT_FOUND");
        error(create("{\"clientId\":\"" + foreignClient + "\",\"serviceName\":\"Manikür\",\"durationMinutes\":60,"
                + "\"startsAt\":\"" + free(0) + "\"}"), 404, "CLIENT_NOT_FOUND");
        error(edit(past, "{\"startsAt\":\"" + free(3) + "\",\"serviceId\":\"" + foreignService + "\"}"), 404, "SERVICE_NOT_FOUND");
        error(edit(past, "{\"startsAt\":\"" + free(3) + "\",\"clientId\":\"" + foreignClient + "\"}"), 404, "CLIENT_NOT_FOUND");
        error(create(body(free(0))), 422, "APPOINTMENT_LIMIT");
    }
}
