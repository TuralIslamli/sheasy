package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import app.sheasy.common.ratelimit.RateLimiter;
import io.micrometer.core.instrument.MeterRegistry;
import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.support.StaticListableBeanFactory;
import org.springframework.data.redis.RedisConnectionFailureException;

/** TECH-44 signal without Redis: it never breaks a list response. */
class ListExportSignalUnitTest {

    private final RateLimiter rateLimiter = mock(RateLimiter.class);
    private final ListExportSignal signal = new ListExportSignal(rateLimiter,
            new StaticListableBeanFactory().getBeanProvider(MeterRegistry.class));

    @Test
    void redisFailureIsSkipped() {
        when(rateLimiter.hit(anyString(), anyLong(), anyLong(), any(Duration.class))).thenThrow(new RedisConnectionFailureException("x"));
        assertThatCode(() -> signal.record(UUID.randomUUID(), 20)).doesNotThrowAnyException();
    }

    @Test
    void emptyPageIsNotCounted() {
        signal.record(UUID.randomUUID(), 0);
        verifyNoInteractions(rateLimiter);
    }
}
