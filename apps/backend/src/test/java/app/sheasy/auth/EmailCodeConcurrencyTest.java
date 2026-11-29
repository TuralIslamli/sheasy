package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.web.servlet.MvcResult;

/**
 * AUTH-01 rule 10a (F-02): verification is one Lua script. Of 20 parallel wrong verifies at most 3 are evaluated; of 2
 * parallel correct verifies exactly one succeeds — through the API for sign-in, and through {@link EmailCodeService} for
 * every purpose.
 */
class EmailCodeConcurrencyTest extends AuthIntegrationTest {

    @Autowired
    EmailCodeService codes;

    @Autowired
    CodeChallengeStore store;

    @Autowired
    PiiHasher hasher;

    @Test
    void twentyParallelWrongVerifiesThroughTheApi() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, "203.0.116.1");
        String bad = wrong(lastCode(email));
        long comparisonsBefore = store.comparisons();

        List<MvcResult> results = parallel(20, () -> verify(challengeId, bad));

        List<Integer> attemptsLeft = new ArrayList<>();
        int locked = 0;
        for (MvcResult result : results) {
            int status = result.getResponse().getStatus();
            assertThat(status).isNotEqualTo(200);
            if (status == 400) {
                assertThat(json(result).path("code").asText()).isEqualTo("OTP_INVALID");
                attemptsLeft.add(json(result).path("details").path("attemptsLeft").asInt());
            } else {
                assertThat(status).isEqualTo(429);
                assertThat(json(result).path("code").asText()).isEqualTo("OTP_ATTEMPTS_EXCEEDED");
                locked++;
            }
        }
        assertThat(attemptsLeft).containsExactlyInAnyOrder(2, 1);
        assertThat(locked).isEqualTo(18);
        assertThat(store.comparisons() - comparisonsBefore).isLessThanOrEqualTo(3);
        String lockKey = "otp:lock:sign_in:" + hasher.hash(email);
        assertThat(redis.hasKey(lockKey)).isTrue();
        assertThat(redis.getExpire(lockKey, TimeUnit.SECONDS)).isBetween(1L, 600L);
    }

    /** Security review AUTH-01 R-1: the resend cooldown is taken atomically before sending. */
    @Test
    void tenParallelStartsForOneAddressSendOneEmail() throws Exception {
        String email = newEmail();
        AtomicInteger ip = new AtomicInteger();

        List<MvcResult> results = parallel(10, () -> start(email, "203.0.117." + ip.incrementAndGet()));

        int accepted = 0;
        for (MvcResult result : results) {
            if (result.getResponse().getStatus() == 202) {
                accepted++;
            } else {
                EmailCodeLimitsTest.assertRateLimited(result, "OTP_RESEND_TOO_EARLY");
            }
        }
        assertThat(accepted).isEqualTo(1);
        assertThat(stub().messagesTo(email)).hasSize(1);
    }

    /** R-1 + rule 9: a failed send gives the cooldown back, so the master can ask again at once. */
    @Test
    void failedSendReleasesTheCooldown() throws Exception {
        String email = newEmail();
        stub().setFailing(true);
        assertThat(start(email, "203.0.117.100").getResponse().getStatus()).isEqualTo(503);
        stub().setFailing(false);

        startOk(email, "203.0.117.101");
        assertThat(stub().messagesTo(email)).hasSize(1);
    }

    @Test
    void twoParallelCorrectVerifiesThroughTheApi() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, "203.0.116.2");
        String code = lastCode(email);

        List<MvcResult> results = parallel(2, () -> verify(challengeId, code));

        List<Integer> statuses = results.stream().map(r -> r.getResponse().getStatus()).toList();
        assertThat(statuses).containsExactlyInAnyOrder(200, 400);
        for (MvcResult result : results) {
            if (result.getResponse().getStatus() == 400) {
                assertThat(json(result).path("code").asText()).isEqualTo("OTP_EXPIRED");
            }
        }
        assertThat(redis.opsForZSet().zCard("rt:user:" + userIdByEmail(email))).isEqualTo(1L);
    }

    @ParameterizedTest
    @EnumSource(CodePurpose.class)
    void twentyParallelWrongVerifiesForEveryPurpose(CodePurpose purpose) throws Exception {
        Challenge challenge = challenge(purpose);
        String bad = wrong(challenge.code());
        long comparisonsBefore = store.comparisons();

        List<Object> outcomes = parallel(20, () -> outcome(() -> codes.verify(challenge.id(), bad, purpose,
                challenge.userId(), "198.51.100.9")));

        List<Integer> attemptsLeft = new ArrayList<>();
        int locked = 0;
        for (Object outcome : outcomes) {
            if (outcome instanceof RateLimitExceededException limited) {
                assertThat(limited.code().name()).isEqualTo("OTP_ATTEMPTS_EXCEEDED");
                locked++;
            } else {
                assertThat(outcome).isInstanceOf(ApiException.class);
                ApiException error = (ApiException) outcome;
                assertThat(error.code().name()).isEqualTo("OTP_INVALID");
                attemptsLeft.add((Integer) error.details().get("attemptsLeft"));
            }
        }
        assertThat(attemptsLeft).containsExactlyInAnyOrder(2, 1);
        assertThat(locked).isEqualTo(18);
        assertThat(store.comparisons() - comparisonsBefore).isLessThanOrEqualTo(3);
        String lockKey = "otp:lock:" + purpose + ":" + challenge.emailHash();
        assertThat(redis.getExpire(lockKey, TimeUnit.SECONDS)).isBetween(1L, 600L);
    }

    @ParameterizedTest
    @EnumSource(CodePurpose.class)
    void twoParallelCorrectVerifiesForEveryPurpose(CodePurpose purpose) throws Exception {
        Challenge challenge = challenge(purpose);

        List<Object> outcomes = parallel(2, () -> outcome(() -> codes.verify(challenge.id(), challenge.code(), purpose,
                challenge.userId(), "198.51.100.9")));

        long ok = outcomes.stream().filter(o -> o instanceof EmailCodeService.VerifiedChallenge).count();
        assertThat(ok).isEqualTo(1);
        assertThat(outcomes).anySatisfy(o -> {
            assertThat(o).isInstanceOf(ApiException.class);
            assertThat(((ApiException) o).code().name()).isEqualTo("OTP_EXPIRED");
        });
    }

    @Test
    void challengeOfAnotherPurposeOrUserIsExpired() {
        Challenge challenge = challenge(CodePurpose.account_deletion);
        assertThat(outcome(() -> codes.verify(challenge.id(), challenge.code(), CodePurpose.email_change_current,
                challenge.userId(), "198.51.100.9"))).isInstanceOfSatisfying(ApiException.class,
                e -> assertThat(e.code().name()).isEqualTo("OTP_EXPIRED"));
        assertThat(outcome(() -> codes.verify(challenge.id(), challenge.code(), CodePurpose.account_deletion,
                UUID.randomUUID(), "198.51.100.9"))).isInstanceOfSatisfying(ApiException.class,
                e -> assertThat(e.code().name()).isEqualTo("OTP_EXPIRED"));
        // Neither check consumed the challenge.
        assertThat(outcome(() -> codes.verify(challenge.id(), challenge.code(), CodePurpose.account_deletion,
                challenge.userId(), "198.51.100.9"))).isInstanceOf(EmailCodeService.VerifiedChallenge.class);
    }

    private Challenge challenge(CodePurpose purpose) {
        UUID id = UUID.randomUUID();
        UUID userId = purpose == CodePurpose.sign_in ? null : UUID.randomUUID();
        String code = "042917";
        String emailHash = hasher.hash(newEmail());
        store.create(id, purpose, emailHash, codes.codeHash(code, id),
                userId == null ? Map.of() : Map.of("userId", userId.toString()));
        return new Challenge(id, code, userId, emailHash);
    }

    private static Object outcome(Callable<Object> call) {
        try {
            return call.call();
        } catch (Exception e) {
            return e;
        }
    }

    private static <T> List<T> parallel(int threads, Callable<T> call) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(threads);
        CyclicBarrier barrier = new CyclicBarrier(threads);
        try {
            List<Future<T>> futures = new ArrayList<>();
            for (int i = 0; i < threads; i++) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return call.call();
                }));
            }
            List<T> results = new ArrayList<>();
            for (Future<T> future : futures) {
                results.add(future.get(30, TimeUnit.SECONDS));
            }
            return results;
        } finally {
            pool.shutdownNow();
        }
    }

    private record Challenge(UUID id, String code, UUID userId, String emailHash) {
    }
}
