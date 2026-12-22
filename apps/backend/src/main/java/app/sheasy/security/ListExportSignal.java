package app.sheasy.security;

import app.sheasy.common.logging.SafeThrowable;
import app.sheasy.common.ratelimit.RateLimiter;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import java.time.Duration;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Component;

/**
 * TECH-44 (Leyla CLIENT-01 F-2): a signal, not a limit. Counts the items each user receives from the client and appointment
 * lists in a fixed 60 min window ({@code rl:export:{userId}}); the request that takes the total to {@link #ITEMS_PER_HOUR}
 * increments {@code sheasy.list.export.large} and logs one {@code WARN list_export_large} with the user id only. The response
 * is never changed, and a Redis failure only skips the count.
 */
@Component
public class ListExportSignal {

    /** A master paging through a few thousand clients plus a busy calendar stays far below; a script at 300 req/min hits it in a minute. */
    static final int ITEMS_PER_HOUR = 10_000;
    static final String METRIC = "sheasy.list.export.large";
    private static final Duration WINDOW = Duration.ofHours(1);
    private static final Logger log = LoggerFactory.getLogger(ListExportSignal.class);

    private final RateLimiter rateLimiter;
    private final MeterRegistry registry;

    ListExportSignal(RateLimiter rateLimiter, ObjectProvider<MeterRegistry> registry) {
        this.rateLimiter = rateLimiter;
        this.registry = registry.getIfAvailable(SimpleMeterRegistry::new);
    }

    public void record(UUID userId, int items) {
        if (items == 0) {
            return;
        }
        try {
            long total = rateLimiter.hit("rl:export:" + userId, items, ITEMS_PER_HOUR, WINDOW).count();
            // Only the request that crosses the threshold signals: one alert per user per window.
            if (total >= ITEMS_PER_HOUR && total - items < ITEMS_PER_HOUR) {
                Counter.builder(METRIC).register(registry).increment();
                log.warn("list_export_large userId={} items={}", userId, total);
            }
        } catch (DataAccessException e) {
            log.warn("list_export_count_skipped {}", SafeThrowable.describe(e));
        }
    }

    MeterRegistry registry() {
        return registry;
    }
}
