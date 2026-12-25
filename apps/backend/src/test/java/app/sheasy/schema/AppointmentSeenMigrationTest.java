package app.sheasy.schema;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.transaction.support.TransactionTemplate;

/** BOOK-04a S-AC8: V11 marks existing online bookings as seen and leaves manual ones empty. */
class AppointmentSeenMigrationTest extends IntegrationTest {

    @Autowired
    DataSource dataSource;

    @Autowired
    TransactionTemplate tx;

    @Test
    void v11OnTopOfV10WithData() {
        String schema = "book04_" + UUID.randomUUID().toString().replace("-", "");
        String s = schema + ".";
        flyway(schema, "10").migrate();
        UUID business = UUID.randomUUID();
        String slug = "usta-" + business.toString().substring(0, 8);
        tx.executeWithoutResult(status -> {
            jdbc.update("INSERT INTO " + s + "business_slugs (slug, business_id, source) VALUES (?, ?, 'random')", slug, business);
            jdbc.update("INSERT INTO " + s + "businesses (id, slug) VALUES (?, ?)", business, slug);
        });
        UUID online = appointment(s, business, "online");
        UUID manual = appointment(s, business, "manual");
        String updatedAt = "SELECT updated_at::text FROM " + s + "appointments WHERE id = ?";
        String before = jdbc.queryForObject(updatedAt, String.class, online);

        flyway(schema, "11").migrate();

        assertThat(seen(s, online)).isTrue();
        assertThat(seen(s, manual)).isFalse();
        assertThat(jdbc.queryForObject(updatedAt, String.class, online)).isEqualTo(before);
        assertThat(seen(s, appointment(s, business, "online"))).isFalse();
        assertThatThrownBy(() -> jdbc.update("UPDATE " + s + "appointments SET seen_at = now() WHERE id = ?", manual))
                .isInstanceOf(DataIntegrityViolationException.class);
        jdbc.execute("DROP SCHEMA " + schema + " CASCADE");
    }

    private UUID appointment(String s, UUID business, String source) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO " + s + "appointments (id, business_id, service_name, duration_minutes, starts_at, ends_at, source) "
                + "VALUES (?, ?, 'X', 30, '2026-11-01T10:00:00Z', '2026-11-01T10:30:00Z', ?)", id, business, source);
        return id;
    }

    private boolean seen(String s, UUID id) {
        return jdbc.queryForObject("SELECT seen_at IS NOT NULL FROM " + s + "appointments WHERE id = ?", Boolean.class, id);
    }

    private Flyway flyway(String schema, String target) {
        return Flyway.configure().dataSource(dataSource).schemas(schema).locations("classpath:db/migration").target(target)
                .ignoreMigrationPatterns("*:pending").load();
    }
}
