package app.sheasy.support;

import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;

/** {@link InfraTest} plus probe endpoints ({@link TestEndpoints}) and helpers. */
@Import(TestEndpoints.class)
public abstract class IntegrationTest extends InfraTest {

    @Autowired
    protected MockMvc mvc;

    @Autowired
    protected JdbcTemplate jdbc;

    /** Inserts a user whose password was changed at {@code passwordChangedAtSql} (SQL expression, e.g. {@code now()}). */
    protected UUID createUser(String passwordChangedAtSql) {
        UUID id = UUID.randomUUID();
        String phone = "+99450" + ThreadLocalRandom.current().nextInt(1_000_000, 10_000_000);
        jdbc.update("INSERT INTO users (id, phone_number, password_hash, password_changed_at, terms_accepted_at, "
                + "terms_version, privacy_policy_version) VALUES (?, ?, 'x', " + passwordChangedAtSql
                + ", now(), '2026-12-01', '2026-12-01')", id, phone);
        return id;
    }

    protected UUID createUser() {
        return createUser("now() - interval '1 hour'");
    }

    protected static String uniqueKey() {
        return UUID.randomUUID().toString();
    }
}
