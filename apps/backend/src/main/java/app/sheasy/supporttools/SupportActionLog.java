package app.sheasy.supporttools;

import java.sql.Timestamp;
import java.time.Clock;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * SUP-T9 writer (specs/support-tools.md §5.3): one {@code support_actions} row plus the {@code INFO support_action} line.
 * JdbcTemplate joins the caller's transaction, so a change and its row commit or roll back together. Never stores or
 * logs email, phone, slug, search input or bodies (§5.4).
 */
@Component
public class SupportActionLog {

    private static final Logger log = LoggerFactory.getLogger(SupportActionLog.class);

    private final JdbcTemplate jdbc;
    private final Clock clock;

    public SupportActionLog(JdbcTemplate jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    /** {@code outcome}: {@code ok}, {@code preview} or the {@code ErrorCode} name that stopped the command. */
    public void record(SupportCall call, String action, UUID userId, String outcome) {
        jdbc.update("INSERT INTO support_actions (id, actor, action, user_id, ticket_no, outcome, at) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?)", UUID.randomUUID(), call.actor(), action, userId, call.ticket(), outcome,
                Timestamp.from(clock.instant()));
        call.markRecorded();
        log.info("support_action action={} actor={} ticket={} userId={} outcome={}", action, call.actor(), call.ticket(),
                userId, outcome);
    }
}
