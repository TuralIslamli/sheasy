package app.sheasy.supporttools;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** SUP-T9 (specs/support-tools.md §5.2): rows older than 730 days are deleted daily. Idempotent. */
@Component
class SupportActionsRetention {

    private static final Logger log = LoggerFactory.getLogger(SupportActionsRetention.class);
    static final Duration KEEP = Duration.ofDays(730);

    private final JdbcTemplate jdbc;
    private final Clock clock;

    SupportActionsRetention(JdbcTemplate jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    @Scheduled(cron = "0 50 3 * * *", zone = "Asia/Baku")
    int deleteOld() {
        int rows = jdbc.update("DELETE FROM support_actions WHERE at < ?", Timestamp.from(clock.instant().minus(KEEP)));
        log.info("support_actions_deleted rows={}", rows);
        return rows;
    }
}
