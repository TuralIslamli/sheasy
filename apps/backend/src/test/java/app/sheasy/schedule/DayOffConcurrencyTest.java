package app.sheasy.schedule;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;

/** PROFILE-05 rule 9: writes take the per-business lock, so parallel overlapping creates never both succeed. */
class DayOffConcurrencyTest extends ScheduleTestBase {

    @Test
    void parallelOverlappingCreatesGiveOneCreatedAndOneOverlap() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            for (int run = 0; run < 10; run++) {
                LocalDate start = today().plusDays(10L * run + 1);
                CyclicBarrier barrier = new CyclicBarrier(2);
                List<Future<Integer>> futures = new ArrayList<>();
                for (int i = 0; i < 2; i++) {
                    LocalDate end = start.plusDays(i + 1);
                    futures.add(pool.submit(() -> {
                        barrier.await(10, TimeUnit.SECONDS);
                        return create(start, end).getResponse().getStatus();
                    }));
                }
                List<Integer> statuses = new ArrayList<>();
                for (Future<Integer> future : futures) {
                    statuses.add(future.get(60, TimeUnit.SECONDS));
                }
                assertThat(statuses).as("run %d", run).containsExactlyInAnyOrder(201, 409);
            }
        } finally {
            pool.shutdownNow();
        }
        assertThat(count("SELECT count(*) FROM days_off WHERE business_id = ?", business)).isEqualTo(10);
    }
}
