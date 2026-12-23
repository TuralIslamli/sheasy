package app.sheasy.schema;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.transaction.support.TransactionTemplate;

/** CLIENT-02 S21: V10 on a database with data changes no row; afterwards a deleted client leaves its appointments. */
class ClientDeletionMigrationTest extends IntegrationTest {

    @Autowired
    DataSource dataSource;

    @Autowired
    TransactionTemplate tx;

    @Test
    void v10OnTopOfV9WithData() {
        String schema = "client02_" + UUID.randomUUID().toString().replace("-", "");
        String s = schema + ".";
        flyway(schema, "9").migrate();
        UUID business = UUID.randomUUID();
        String slug = "usta-" + business.toString().substring(0, 8);
        tx.executeWithoutResult(status -> {
            jdbc.update("INSERT INTO " + s + "business_slugs (slug, business_id, source) VALUES (?, ?, 'random')", slug, business);
            jdbc.update("INSERT INTO " + s + "businesses (id, slug) VALUES (?, ?)", business, slug);
        });
        UUID past = client(s, business, "Past");
        UUID online = client(s, business, "Online");
        UUID target = client(s, business, "Target");
        client(s, business, "Empty");
        appointment(s, business, past, "completed", "manual", null);
        appointment(s, business, past, "cancelled", "manual", null);
        booking(s, business, appointment(s, business, online, "completed", "online", "Other name"));
        // Booked by «Online», then moved to «Target» (TECH-56).
        booking(s, business, appointment(s, business, target, "scheduled", "online", "Other name"));
        String before = snapshot(s);

        Flyway latest = flyway(schema, "10");
        latest.validate();
        latest.migrate();

        assertThat(snapshot(s)).isEqualTo(before);
        assertThat(jdbc.update("DELETE FROM " + s + "clients WHERE id IN (?, ?)", past, online)).isEqualTo(2);
        assertThat(count(s, "appointments WHERE business_id = ? AND client_id IS NULL", business)).isEqualTo(3);
        assertThat(count(s, "appointments WHERE business_id = ? AND client_id = '" + target + "'", business)).isEqualTo(1);
        assertThat(count(s, "online_bookings WHERE business_id = ?", business)).isEqualTo(2);

        jdbc.update("DELETE FROM " + s + "businesses WHERE id = ?", business);
        for (String table : new String[] {"clients", "appointments", "online_bookings"}) {
            assertThat(count(s, table + " WHERE business_id = ?", business)).as(table).isZero();
        }
        jdbc.execute("DROP SCHEMA " + schema + " CASCADE");
    }

    private UUID client(String s, UUID business, String name) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO " + s + "clients (id, business_id, name) VALUES (?, ?, ?)", id, business, name);
        return id;
    }

    private UUID appointment(String s, UUID business, UUID client, String status, String source, String bookedName) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO " + s + "appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, starts_at, "
                + "ends_at, status, source, booked_name, notes) VALUES (?, ?, ?, 'Manikür', 30, 20, '2026-11-01T10:00:00Z', "
                + "'2026-11-01T10:30:00Z', ?, ?, ?, 'qeyd')", id, business, client, status, source, bookedName);
        return id;
    }

    private void booking(String s, UUID business, UUID appointment) {
        jdbc.update("INSERT INTO " + s + "online_bookings (appointment_id, business_id, client_phone_hash, ip_hash, device_hash, locale, "
                + "consent_accepted_at, privacy_policy_version) VALUES (?, ?, repeat('a', 64), repeat('b', 64), repeat('c', 64), 'az', now(), "
                + "'2026-12-01')", appointment, business);
    }

    private String snapshot(String s) {
        return jdbc.queryForObject("SELECT (SELECT string_agg(c::text, ';' ORDER BY id) FROM " + s + "clients c) || (SELECT string_agg(a::text, "
                + "';' ORDER BY id) FROM " + s + "appointments a) || (SELECT string_agg(o::text, ';' ORDER BY appointment_id) FROM " + s
                + "online_bookings o)", String.class);
    }

    private int count(String s, String from, UUID business) {
        return jdbc.queryForObject("SELECT count(*) FROM " + s + from, Integer.class, business);
    }

    private Flyway flyway(String schema, String target) {
        return Flyway.configure().dataSource(dataSource).schemas(schema).locations("classpath:db/migration").target(target)
                .ignoreMigrationPatterns("*:pending").load();
    }
}
