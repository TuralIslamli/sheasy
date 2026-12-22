package app.sheasy.auth;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * SUP-T7 (data-models §11a): every day rows of {@code email_change_log} older than 90 days are deleted. Idempotent, as
 * {@code OnlineBookingRetention}: several instances or a missed run are harmless.
 */
@Component
class EmailChangeLogRetention {

    private static final Logger log = LoggerFactory.getLogger(EmailChangeLogRetention.class);
    static final Duration KEEP = Duration.ofDays(90);

    private final JdbcTemplate jdbc;
    private final Clock clock;

    EmailChangeLogRetention(JdbcTemplate jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    @Scheduled(cron = "0 40 3 * * *", zone = "Asia/Baku")
    int deleteOld() {
        int rows = jdbc.update("DELETE FROM email_change_log WHERE changed_at < ?", Timestamp.from(clock.instant().minus(KEEP)));
        log.info("email_change_log_deleted rows={}", rows);
        return rows;
    }
}
