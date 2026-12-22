package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** Idrak (QA) TECH-44 boundaries of the 2000 future appointments cap (release-1 §6.10 rule 13): only {@code scheduled} future rows count. */
class AppointmentsFutureLimitQaTest extends AppointmentsTestBase {

    /** {@code n} 5-minute rows of {@code status} every 10 minutes from now + {@code fromDays}. */
    void rows(String status, int n, int fromDays) {
        Timestamp from = Timestamp.from(slot(Duration.ofDays(fromDays)));
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, starts_at, "
                + "ends_at, status, source) SELECT gen_random_uuid(), ?, ?, 'X', 5, 0, ?::timestamptz + i * interval '10 minutes', "
                + "?::timestamptz + i * interval '10 minutes' + interval '5 minutes', ?, 'manual' FROM generate_series(0, ? - 1) i",
                business, client(business, "Cavid", null), from, from, status, n);
    }

    static Instant free(int day) {
        return slot(Duration.ofDays(40 + day));
    }

    @Test
    void futureCancelledCompletedAndNoShowRowsAndPastScheduledOnesAreNotCounted() throws Exception {
        rows("scheduled", AppointmentService.FUTURE_LIMIT - 1, 1);
        rows("cancelled", 10, 20);
        rows("completed", 10, 21); // not reachable through the API in the future, but the cap must ignore it anyway
        rows("no_show", 10, 22);
        rows("scheduled", 10, -5);

        appointment(create(body(free(0))), 201); // 2000th
        error(create(body(free(1))), 422, "APPOINTMENT_LIMIT"); // 2001st
    }

    @Test
    void cancellingOneAtTheCapFreesOnePlace() throws Exception {
        rows("scheduled", AppointmentService.FUTURE_LIMIT - 1, 1);
        UUID last = UUID.fromString(appointment(create(body(free(0))), 201).path("id").asText());
        error(create(body(free(1))), 422, "APPOINTMENT_LIMIT");

        appointment(status(last, "cancelled"), 200);
        appointment(create(body(free(1))), 201);
        error(create(body(free(2))), 422, "APPOINTMENT_LIMIT");
    }

    @Test
    void aboveTheCapNewFutureIsRejectedButPastIsAccepted() throws Exception {
        rows("scheduled", AppointmentService.FUTURE_LIMIT + 1, 1);

        error(create(body(free(0))), 422, "APPOINTMENT_LIMIT");
        appointment(create(body(slot(Duration.ofDays(-3)))), 201);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ? AND status = 'scheduled' AND starts_at > now()",
                business)).isEqualTo(AppointmentService.FUTURE_LIMIT + 1);
    }
}
