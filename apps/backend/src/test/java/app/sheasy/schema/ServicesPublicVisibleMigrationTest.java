package app.sheasy.schema;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.transaction.support.TransactionTemplate;

/** AC28: V2 on a database already at V1 keeps active services visible and turns inactive ones into active + hidden. */
class ServicesPublicVisibleMigrationTest extends IntegrationTest {

    @Autowired
    DataSource dataSource;

    @Autowired
    TransactionTemplate tx;

    @Test
    void v2OnTopOfAnAppliedV1() {
        String schema = "fb05_" + UUID.randomUUID().toString().replace("-", "");
        flyway(schema, "1").migrate();
        UUID business = UUID.randomUUID();
        UUID active = UUID.randomUUID();
        UUID inactive = UUID.randomUUID();
        String slug = "usta-" + business.toString().substring(0, 8);
        tx.executeWithoutResult(status -> {
            jdbc.update("INSERT INTO " + schema + ".business_slugs (slug, business_id, source) VALUES (?, ?, 'random')", slug, business);
            jdbc.update("INSERT INTO " + schema + ".businesses (id, slug) VALUES (?, ?)", business, slug);
        });
        jdbc.update("INSERT INTO " + schema + ".services (id, business_id, name, duration_minutes, price_amount, is_active) "
                + "VALUES (?, ?, 'A', 30, 5, true), (?, ?, 'B', 30, 5, false)", active, business, inactive, business);

        Flyway latest = flyway(schema, "latest");
        latest.validate(); // V1 checksum unchanged: no validation error before V2 runs
        latest.migrate();

        String sql = "SELECT is_active::text || '/' || public_visible::text FROM " + schema + ".services WHERE id = ?";
        assertThat(jdbc.queryForObject(sql, String.class, active)).isEqualTo("true/true");
        assertThat(jdbc.queryForObject(sql, String.class, inactive)).isEqualTo("true/false");
        jdbc.execute("DROP SCHEMA " + schema + " CASCADE");
    }

    private Flyway flyway(String schema, String target) {
        return Flyway.configure().dataSource(dataSource).schemas(schema).locations("classpath:db/migration").target(target)
                .ignoreMigrationPatterns("*:pending").load();
    }
}
