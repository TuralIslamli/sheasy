package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import app.sheasy.support.IntegrationTest;
import jakarta.persistence.EntityManager;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.transaction.support.TransactionTemplate;

/** Leyla AUTH-00 review п.1: a rejected row (with a client name) must not reach logs or exception messages. */
@ExtendWith(OutputCaptureExtension.class)
class DatabaseErrorLoggingTest extends IntegrationTest {

    private static final String MARKER = "AyselMarkerQ7";

    @Autowired
    EntityManager entityManager;

    @Autowired
    TransactionTemplate tx;

    @Test
    void constraintViolationThroughHibernateDoesNotLogTheRow(CapturedOutput output) {
        UUID master = createMaster();
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> entityManager
                .createNativeQuery("INSERT INTO clients (id, master_id, name, phone_number) VALUES (?1, ?2, ?3, '0501234567')")
                .setParameter(1, UUID.randomUUID()).setParameter(2, master).setParameter(3, MARKER)
                .executeUpdate()));

        assertThat(error).isNotNull();
        assertThat(stackTrace(error)).contains("clients_phone_number_ck").doesNotContain(MARKER);
        assertThat(output.getAll()).doesNotContain(MARKER);
    }

    @Test
    void uniqueViolationThroughJdbcDoesNotExposeTheKey(CapturedOutput output) {
        UUID master = createMaster();
        String insert = "INSERT INTO clients (id, master_id, name, phone_number) VALUES (?, ?, ?, ?)";
        jdbc.update(insert, UUID.randomUUID(), master, "First", "+994551119988");
        Throwable error = catchThrowable(() -> jdbc.update(insert, UUID.randomUUID(), master, MARKER, "+994551119988"));

        assertThat(error).isNotNull();
        assertThat(stackTrace(error)).doesNotContain(MARKER).doesNotContain("551119988");
        assertThat(output.getAll()).doesNotContain(MARKER).doesNotContain("551119988");
    }

    private UUID createMaster() {
        UUID user = createUser();
        UUID master = UUID.randomUUID();
        String slug = "m-" + master.toString().substring(0, 8);
        tx.executeWithoutResult(status -> {
            jdbc.update("INSERT INTO master_profiles (id, user_id, slug) VALUES (?, ?, ?)", master, user, slug);
            jdbc.update("INSERT INTO master_slugs (slug, master_id, source) VALUES (?, ?, 'random')", slug, master);
        });
        return master;
    }

    private static String stackTrace(Throwable error) {
        StringWriter writer = new StringWriter();
        error.printStackTrace(new PrintWriter(writer));
        return writer.toString();
    }
}
