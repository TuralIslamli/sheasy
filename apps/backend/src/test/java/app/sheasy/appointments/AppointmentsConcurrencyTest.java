package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MvcResult;

/** APPT-01 rule 10: every write takes the per-business lock, so the overlap check is consistent under parallel requests. */
class AppointmentsConcurrencyTest extends AppointmentsTestBase {

    /** Runs the calls at the same moment and returns their results (in the order of the calls). */
    private List<MvcResult> parallel(List<Callable<MvcResult>> calls) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(calls.size());
        CyclicBarrier barrier = new CyclicBarrier(calls.size());
        List<MvcResult> results = new ArrayList<>();
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (Callable<MvcResult> call : calls) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return call.call();
                }));
            }
            for (Future<MvcResult> future : futures) {
                results.add(future.get(60, TimeUnit.SECONDS));
            }
        } finally {
            pool.shutdownNow();
        }
        return results;
    }

    private static List<Integer> statuses(List<MvcResult> results) {
        return results.stream().map(result -> result.getResponse().getStatus()).toList();
    }

    private void assertOverlapRefusals(List<MvcResult> results) throws Exception {
        for (MvcResult result : results) {
            if (result.getResponse().getStatus() == 409) {
                error(result, 409, "APPOINTMENT_OVERLAP");
            }
        }
    }

    @Test
    void twoParallelPostsIntoOneSlotGiveOneCreatedAndOneOverlap() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        String first = body(at);
        String second = body(at.plus(Duration.ofMinutes(30))).replace("Aysel Məmmədova", "Başqa Ad").replace("+994501112233", "+994501112244");

        List<MvcResult> results = parallel(List.of(() -> create(first), () -> create(second)));

        assertThat(statuses(results)).containsExactlyInAnyOrder(201, 409);
        assertOverlapRefusals(results);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", business)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'appointment.created'", business)).isEqualTo(1);
        // The loser's new client was rolled back together with its appointment.
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", business)).isEqualTo(1);
    }

    @Test
    void parallelPostsOfTheSameNewPhoneIntoFreeSlotsShareOneClient() throws Exception {
        Instant at = slot(Duration.ofDays(3));

        List<MvcResult> results = parallel(List.of(() -> create(body(at)), () -> create(body(at.plus(Duration.ofHours(2)))),
                () -> create(body(at.plus(Duration.ofHours(4))))));

        assertThat(statuses(results)).containsExactly(201, 201, 201);
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ? AND phone_number = '+994501112233'", business)).isEqualTo(1);
        assertThat(count("SELECT count(DISTINCT client_id) FROM appointments WHERE business_id = ?", business)).isEqualTo(1);
    }

    @Test
    void twoParallelEditsIntoOneSlotGiveOneOkAndOneOverlap() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        UUID owner = client(business, "Leyla", null);
        UUID a = row(business, owner, "scheduled", at.plus(Duration.ofHours(3)), 60);
        UUID b = row(business, owner, "scheduled", at.plus(Duration.ofHours(6)), 60);
        String into = "{\"startsAt\":\"" + at + "\"}";

        List<MvcResult> results = parallel(List.of(() -> edit(a, into), () -> edit(b, into)));

        assertThat(statuses(results)).containsExactlyInAnyOrder(200, 409);
        assertOverlapRefusals(results);
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ? AND starts_at = ?", business, java.sql.Timestamp.from(at))).isEqualTo(1);
    }

    @Test
    void aStatusChangeAndAnEditRunOneAfterTheOther() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID id = row(business, owner, "scheduled", slot(Duration.ofDays(-3)), 60);
        String move = "{\"notes\":\"yeni\"}";

        List<MvcResult> results = parallel(List.of(() -> status(id, "completed"), () -> edit(id, move)));

        // Either the edit ran first (200, 200) or the status change did (the edit is then 409 APPOINTMENT_NOT_EDITABLE).
        assertThat(statuses(results).get(0)).isEqualTo(200);
        assertThat(statuses(results).get(1)).isIn(200, 409);
        JsonNode stored = appointment(fetch(id), 200);
        assertThat(stored.path("status").asText()).isEqualTo("completed");
    }

    @Test
    void twoParallelCreatesWithTheSameNewServiceNameShareOneService() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        String first = body(at).replace("Manikür", "Kirpik");
        String second = body(at.plus(Duration.ofHours(3))).replace("Manikür", "kirpik");

        List<MvcResult> results = parallel(List.of(() -> create(first), () -> create(second)));

        assertThat(statuses(results)).containsExactly(201, 201);
        assertThat(appointment(results.get(0), 201).path("serviceId").asText()).isEqualTo(appointment(results.get(1), 201).path("serviceId").asText());
        assertThat(count("SELECT count(*) FROM services WHERE business_id = ? AND lower(name) = 'kirpik'", business)).isEqualTo(1);
    }

    @Test
    void anAppointmentWithANewServiceNameAndAParallelPostOfTheServiceNeverFail() throws Exception {
        String appointment = body(slot(Duration.ofDays(3))).replace("Manikür", "Kirpik");
        String service = "{\"name\":\"kirpik\",\"durationMinutes\":30,\"priceAmount\":\"5.00\"}";

        List<MvcResult> results = parallel(List.of(() -> create(appointment),
                () -> send(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post("/v1/services")
                        .contentType(org.springframework.http.MediaType.APPLICATION_JSON).content(service), token)));

        assertThat(statuses(results).get(0)).isEqualTo(201);
        assertThat(statuses(results).get(1)).isIn(201, 409);
        assertThat(count("SELECT count(*) FROM services WHERE business_id = ? AND deleted_at IS NULL AND lower(name) = 'kirpik'", business)).isEqualTo(1);
        assertThat(appointment(results.get(0), 201).path("serviceId").asText())
                .isEqualTo(jdbc.queryForObject("SELECT id::text FROM services WHERE business_id = ?", String.class, business));
    }
}
