package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.support.IntegrationTest;
import java.sql.Timestamp;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.transaction.support.TransactionTemplate;

/** SUP-T9 (specs/support-tools.md §5): table {@code support_actions}, writer and retention; AC A9-1…A9-5. */
@ExtendWith(OutputCaptureExtension.class)
class SupportActionsTest extends IntegrationTest {

    @Autowired
    SupportActionLog actions;

    @Autowired
    SupportActionsRetention retention;

    @Autowired
    TransactionTemplate tx;

    private static SupportCall call() {
        return new SupportCall("tural", "2027-001");
    }

    private int rows(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM support_actions WHERE user_id = ?", Integer.class, user);
    }

    /** A9-1. */
    @Test
    void tableHasTheChecksAndIndexesAndNoForeignKey() {
        assertThat(jdbc.queryForList("SELECT column_name FROM information_schema.columns WHERE table_name = 'support_actions' "
                + "ORDER BY ordinal_position", String.class))
                .containsExactly("id", "actor", "action", "user_id", "ticket_no", "outcome", "at");
        assertThat(jdbc.queryForList("SELECT conname FROM pg_constraint WHERE conrelid = 'support_actions'::regclass "
                + "ORDER BY conname", String.class)).containsExactly("support_actions_action_ck", "support_actions_actor_ck",
                "support_actions_outcome_ck", "support_actions_pk", "support_actions_ticket_ck");
        assertThat(jdbc.queryForList("SELECT indexname FROM pg_indexes WHERE tablename = 'support_actions'", String.class))
                .containsExactlyInAnyOrder("support_actions_pk", "support_actions_user_idx", "support_actions_at_idx");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM pg_constraint WHERE conrelid = 'support_actions'::regclass "
                + "AND contype = 'f'", Integer.class)).isZero();
    }

    /** A9-2. */
    @ParameterizedTest
    @CsvSource({"tural,other,2027-001,ok", "tural,revoke_sessions,x,ok", "Tural,revoke_sessions,2027-001,ok",
            "tural,revoke_sessions,2027-001,Not_Found", "tural,revoke_sessions,2027-001,ok!"})
    void checkConstraintsRejectBadValues(String actor, String action, String ticket, String outcome) {
        assertThatThrownBy(() -> jdbc.update("INSERT INTO support_actions (id, actor, action, ticket_no, outcome) "
                + "VALUES (gen_random_uuid(), ?, ?, ?, ?)", actor, action, ticket, outcome))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void recordWritesOneRowWithoutPii(CapturedOutput output) {
        UUID user = createUser();

        actions.record(call(), "revoke_sessions", user, "ok");

        assertThat(jdbc.queryForMap("SELECT actor, action, ticket_no, outcome FROM support_actions WHERE user_id = ?", user))
                .containsEntry("actor", "tural").containsEntry("action", "revoke_sessions")
                .containsEntry("ticket_no", "2027-001").containsEntry("outcome", "ok");
        assertThat(output.getOut()).contains("support_action action=revoke_sessions actor=tural ticket=2027-001 userId="
                + user + " outcome=ok");
    }

    /** A9-3. */
    @Test
    void retentionDeletesRowsOlderThan730Days(CapturedOutput output) {
        UUID old = UUID.randomUUID();
        UUID recent = UUID.randomUUID();
        for (UUID[] row : List.of(new UUID[] {old}, new UUID[] {recent})) {
            jdbc.update("INSERT INTO support_actions (id, actor, action, user_id, ticket_no, outcome, at) "
                    + "VALUES (gen_random_uuid(), 'tural', 'find_email', ?, '2025-001', 'ok', ?)", row[0],
                    Timestamp.from(clock.instant().minus(Duration.ofDays(row[0] == old ? 731 : 729))));
        }

        int deleted = retention.deleteOld();

        assertThat(deleted).isPositive();
        assertThat(rows(old)).isZero();
        assertThat(rows(recent)).isEqualTo(1);
        assertThat(output.getOut()).contains("support_actions_deleted rows=" + deleted);
    }

    /** A9-4. */
    @Test
    void rowsSurviveTheDeletionOfTheirUser() {
        UUID user = createUser();
        actions.record(call(), "delete_account", user, "ok");

        jdbc.update("DELETE FROM users WHERE id = ?", user);

        assertThat(rows(user)).isEqualTo(1);
    }

    /** A9-5. */
    @Test
    void recordJoinsTheCallersTransaction() {
        UUID user = createUser();

        tx.executeWithoutResult(status -> {
            actions.record(call(), "revoke_sessions", user, "ok");
            status.setRollbackOnly();
        });

        assertThat(rows(user)).isZero();
    }
}
