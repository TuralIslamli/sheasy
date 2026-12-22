package app.sheasy.booking;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * TECH-19 (release-1 §6.13 rule 8, data-models §10, SECURITY.md; Leyla BOOKING-02 F-2): every day {@code ip_hash} and
 * {@code device_hash} of online bookings older than 90 days are nulled. The update is idempotent, so running it on
 * several instances at once is harmless; a missed run is caught up by the next one.
 */
@Component
class OnlineBookingRetention {

    private static final Logger log = LoggerFactory.getLogger(OnlineBookingRetention.class);
    static final Duration KEEP = Duration.ofDays(90);

    private final JdbcTemplate jdbc;
    private final Clock clock;

    OnlineBookingRetention(JdbcTemplate jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    @Scheduled(cron = "0 30 3 * * *", zone = "Asia/Baku")
    int nullOldHashes() {
        int rows = jdbc.update("UPDATE online_bookings SET ip_hash = NULL, device_hash = NULL "
                        + "WHERE created_at < ? AND (ip_hash IS NOT NULL OR device_hash IS NOT NULL)",
                Timestamp.from(clock.instant().minus(KEEP)));
        log.info("online_booking_hashes_nulled rows={}", rows);
        return rows;
    }
}
