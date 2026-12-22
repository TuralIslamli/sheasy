package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;

/**
 * TECH-06 (Idrak PROFILE-01 backlog p.5): two parallel first {@code onboardingCompleted = true} take the per-business
 * lock, so both get 200, one {@code onboarding.completed} event is written and both see the same timestamp.
 */
class OnboardingCompletedConcurrencyTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Test
    void parallelFirstCompletionsGiveTwoOksAndOneEvent() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            for (int run = 0; run < 10; run++) {
                UUID user = createUser();
                UUID business = createBusiness(user);
                String token = jwtService.issueAccessToken(user);
                CyclicBarrier barrier = new CyclicBarrier(2);
                List<Future<Integer>> futures = new ArrayList<>();
                for (int i = 0; i < 2; i++) {
                    futures.add(pool.submit(() -> {
                        barrier.await(10, TimeUnit.SECONDS);
                        return mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                                        .contentType(MediaType.APPLICATION_JSON).content("{\"onboardingCompleted\":true}"))
                                .andReturn().getResponse().getStatus();
                    }));
                }
                for (Future<Integer> future : futures) {
                    assertThat(future.get(60, TimeUnit.SECONDS)).as("run %d", run).isEqualTo(200);
                }
                assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? "
                        + "AND event_type = 'onboarding.completed'", Integer.class, business)).as("run %d", run).isEqualTo(1);
                assertThat(jdbc.queryForObject("SELECT onboarding_completed_at IS NOT NULL FROM businesses WHERE id = ?",
                        Boolean.class, business)).isTrue();
            }
        } finally {
            pool.shutdownNow();
        }
    }
}
