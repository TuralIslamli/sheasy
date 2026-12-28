package app.sheasy.devices;

import java.time.Clock;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * TECH-148: a registration that went silent must not outlive its session. Every day rows not seen for {@link #KEEP} are
 * deleted; {@link DeviceService#pushTargets} skips them even before that. A missed run is caught up by the next one.
 */
@Component
class DeviceRetention {

    private static final Logger log = LoggerFactory.getLogger(DeviceRetention.class);

    /** Longer than the 30 idle days after which a session ends (release-1 §6.4). */
    static final Duration KEEP = Duration.ofDays(35);

    private final DeviceRepository repository;
    private final Clock clock;

    DeviceRetention(DeviceRepository repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }

    @Scheduled(cron = "0 10 4 * * *", zone = "Asia/Baku")
    int deleteStale() {
        int rows = repository.deleteSeenBefore(clock.instant().minus(KEEP));
        log.info("stale_devices_deleted rows={}", rows);
        return rows;
    }
}
