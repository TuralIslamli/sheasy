package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.when;

import java.time.Duration;
import java.time.Instant;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;

/**
 * Leyla BOOKING-02 F-1 and F-8: Redis failing after the commit or while cleaning up an error never changes the answer.
 * The collaborators of the shared {@link PublicBookingService} bean are swapped for the test and restored after it, so
 * no extra Spring context is started.
 */
@ExtendWith(OutputCaptureExtension.class)
class PublicBookingRedisFailureTest extends BookingTestBase {

    @Autowired
    PublicBookingService bean;

    @Autowired
    BookingIdempotency idempotency;

    @Autowired
    StringRedisTemplate redis;

    private PublicBookingService target() {
        return AopTestUtils.getTargetObject(bean);
    }

    @AfterEach
    void restore() {
        ReflectionTestUtils.setField(target(), "idempotency", idempotency);
        ReflectionTestUtils.setField(target(), "redis", redis);
    }

    @Test
    void redisDownAfterCommitStillGives201(CapturedOutput output) throws Exception {
        BookingIdempotency failing = spy(idempotency);
        doThrow(new RedisConnectionFailureException("down")).when(failing).complete(any(), any(), any());
        ReflectionTestUtils.setField(target(), "idempotency", failing);
        Master m = master();
        String key = uniqueKey();

        created(book(m.slug(), body(m, WEDNESDAY_10), key, uniqueKey(), randomIp()));

        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isEqualTo(1);
        assertThat(output.getAll()).contains("booking_idempotency_store_error").doesNotContain(key, "Aysel");
    }

    @Test
    void redisDownWhileReleasingKeepsThe409And429(CapturedOutput output) throws Exception {
        BookingIdempotency failing = spy(idempotency);
        doThrow(new RedisConnectionFailureException("down")).when(failing).release(any());
        ReflectionTestUtils.setField(target(), "idempotency", failing);
        Master m = master();
        String phone = phone();
        created(book(m, body(m, WEDNESDAY_10, "Aysel", phone)));
        created(book(m, body(m, "2026-12-02T12:00", "Aysel", phone)));

        error(book(m, body(m, WEDNESDAY_10)), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-02T14:00", "Aysel", phone)), 429, "BOOKING_LIMIT_REACHED");

        assertThat(output.getAll()).contains("booking_idempotency_release_error");
    }

    @Test
    void redisDownForTheL5AlertKeepsThe429(CapturedOutput output) throws Exception {
        Master m = master();
        Instant now = clock.instant();
        for (int i = 0; i < 20; i++) {
            seed(m.business(), hasher.hash(phone()), null, null, now.minusSeconds(60),
                    baku("2026-12-05T10:00").plus(Duration.ofHours(i)));
        }
        StringRedisTemplate failingRedis = mock(StringRedisTemplate.class);
        @SuppressWarnings("unchecked")
        ValueOperations<String, String> values = mock(ValueOperations.class);
        when(failingRedis.opsForValue()).thenReturn(values);
        when(values.setIfAbsent(any(), any(), any(Duration.class))).thenThrow(new RedisConnectionFailureException("down"));
        ReflectionTestUtils.setField(target(), "redis", failingRedis);

        error(book(m, body(m, WEDNESDAY_10)), 429, "BOOKING_LIMIT_REACHED");

        assertThat(output.getAll()).contains("booking_limit_alert_error");
    }
}
