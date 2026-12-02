package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.fasterxml.jackson.databind.JsonNode;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/**
 * BOOKING-02 races (20 runs each): the booking transaction takes the per-business lock before readiness, the slot check
 * and the limits, so it is serialized with other bookings, manual appointments (APPT-01) and days off (PROFILE-05 F-3).
 */
class PublicBookingConcurrencyTest extends BookingTestBase {

    private static final int RUNS = 20;

    private final ExecutorService pool = Executors.newFixedThreadPool(10);

    @AfterEach
    void stop() {
        pool.shutdownNow();
    }

    @Test
    void tenParallelBookingsOfOneSlotGiveExactlyOne201() throws Exception {
        for (int run = 0; run < RUNS; run++) {
            Master m = master();
            List<Callable<MvcResult>> requests = new ArrayList<>();
            for (int i = 0; i < 10; i++) {
                requests.add(() -> book(m, body(m, WEDNESDAY_10)));
            }
            List<Integer> statuses = statuses(race(requests));
            assertThat(statuses).as("run %d", run).containsOnly(201, 409).filteredOn(s -> s == 201).hasSize(1);
            assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).as("run %d", run).isEqualTo(1);
        }
    }

    @Test
    void onlineBookingAgainstManualAppointmentNeverBothTakeTheSlot() throws Exception {
        for (int run = 0; run < RUNS; run++) {
            Master m = master();
            String token = token(m);
            String manual = JSON.writeValueAsString(Map.of("client", Map.of("name", "Nərmin"), "serviceId", m.service().toString(),
                    "startsAt", baku(WEDNESDAY_10).toString()));
            List<MvcResult> results = race(List.of(() -> book(m, body(m, WEDNESDAY_10)),
                    () -> mvc.perform(post("/v1/appointments").contentType(MediaType.APPLICATION_JSON).content(manual)
                            .header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn()));
            List<Integer> statuses = statuses(results);
            assertThat(statuses).as("run %d", run).containsExactlyInAnyOrder(201, 409);
            String code = JSON.readTree(results.get(statuses.indexOf(409)).getResponse().getContentAsString()).path("code").asText();
            assertThat(code).isIn("SLOT_UNAVAILABLE", "APPOINTMENT_OVERLAP");
            assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
        }
    }

    /**
     * Leyla F-3 (PROFILE-05): a day off and a booking of the same date in parallel. Either the day off came first and the
     * booking is {@code 409}, or the booking came first and then shows as a schedule conflict of the day off.
     */
    @Test
    void dayOffAgainstOnlineBookingNeverLeavesAHiddenBooking() throws Exception {
        for (int run = 0; run < RUNS; run++) {
            Master m = master();
            String token = token(m);
            List<MvcResult> results = race(List.of(() -> book(m, body(m, WEDNESDAY_10)),
                    () -> mvc.perform(post("/v1/me/days-off").contentType(MediaType.APPLICATION_JSON)
                            .content("{\"startDate\":\"2026-12-02\",\"endDate\":\"2026-12-02\"}")
                            .header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn()));
            int booking = results.get(0).getResponse().getStatus();
            assertThat(results.get(1).getResponse().getStatus()).as("run %d day off", run).isEqualTo(201);
            assertThat(booking).as("run %d booking", run).isIn(201, 409);
            if (booking == 409) {
                error(results.get(0), 409, "SLOT_UNAVAILABLE");
                assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
            } else {
                String id = created(results.get(0)).path("bookingId").asText();
                JsonNode conflicts = JSON.readTree(mvc.perform(get("/v1/me/schedule-conflicts").param("from", "2026-12-02")
                        .param("to", "2026-12-02").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn()
                        .getResponse().getContentAsString());
                assertThat(conflicts.path("items").findValuesAsText("appointmentId")).as("run %d", run).containsExactly(id);
            }
        }
    }

    private List<MvcResult> race(List<Callable<MvcResult>> requests) throws Exception {
        CyclicBarrier barrier = new CyclicBarrier(requests.size());
        List<Future<MvcResult>> futures = new ArrayList<>();
        for (Callable<MvcResult> request : requests) {
            futures.add(pool.submit(() -> {
                barrier.await(10, TimeUnit.SECONDS);
                return request.call();
            }));
        }
        List<MvcResult> results = new ArrayList<>();
        for (Future<MvcResult> future : futures) {
            results.add(future.get(60, TimeUnit.SECONDS));
        }
        return results;
    }

    private static List<Integer> statuses(List<MvcResult> results) {
        return results.stream().map(r -> r.getResponse().getStatus()).toList();
    }
}
