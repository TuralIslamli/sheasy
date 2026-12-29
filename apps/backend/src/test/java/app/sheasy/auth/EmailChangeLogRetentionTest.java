package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.support.IntegrationTest;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.scheduling.annotation.Scheduled;

/** SUP-T7: rows of {@code email_change_log} older than 90 days are deleted daily (data-models §11a). */
class EmailChangeLogRetentionTest extends IntegrationTest {

    @Autowired
    EmailChangeLogRetention retention;

    UUID log(UUID user, Instant at) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO email_change_log (id, user_id, changed_at, old_email_hash, new_email_hash) "
                + "VALUES (?, ?, ?, repeat('a', 64), repeat('b', 64))", id, user, Timestamp.from(at));
        return id;
    }

    boolean exists(UUID id) {
        return jdbc.queryForObject("SELECT count(*) FROM email_change_log WHERE id = ?", Integer.class, id) == 1;
    }

    @Test
    void rowsOlderThanNinetyDaysAreDeletedAndNewerOnesKept() {
        UUID user = createUser();
        Instant now = clock.instant();
        UUID old = log(user, now.minus(Duration.ofDays(90)).minusSeconds(60));
        UUID fresh = log(user, now.minus(Duration.ofDays(90)).plusSeconds(60));

        assertThat(retention.deleteOld()).isGreaterThanOrEqualTo(1);

        assertThat(exists(old)).isFalse();
        assertThat(exists(fresh)).isTrue();
        retention.deleteOld(); // idempotent
        assertThat(exists(fresh)).isTrue();
    }

    @Test
    void plainTextOrMalformedHashIsRejectedByTheSchema() {
        UUID user = createUser();
        for (String hash : new String[] {"aynur@gmail.com", "A".repeat(64), "a".repeat(63)}) {
            assertThatThrownBy(() -> jdbc.update(
                            "INSERT INTO email_change_log (id, user_id, changed_at, old_email_hash, new_email_hash) "
                                    + "VALUES (?, ?, now(), ?, repeat('b', 64))", UUID.randomUUID(), user, hash))
                    .isInstanceOf(DataIntegrityViolationException.class);
        }
    }

    @Test
    void runsDailyAtNightInBaku() throws Exception {
        Scheduled scheduled = EmailChangeLogRetention.class.getDeclaredMethod("deleteOld").getAnnotation(Scheduled.class);
        assertThat(scheduled.cron()).isEqualTo("0 40 3 * * *");
        assertThat(scheduled.zone()).isEqualTo("Asia/Baku");
    }
}
