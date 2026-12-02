package app.sheasy.support;

import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.support.TransactionTemplate;

/** {@link InfraTest} plus probe endpoints ({@link TestEndpoints}) and helpers. */
@Import(TestEndpoints.class)
public abstract class IntegrationTest extends InfraTest {

    @Autowired
    protected MockMvc mvc;

    @Autowired
    protected JdbcTemplate jdbc;

    @Autowired
    protected TestClock clock;

    @Autowired
    private TransactionTemplate transactions;

    @BeforeEach
    void resetClock() {
        clock.reset();
    }

    /** Inserts a user whose {@code tokens_valid_after} is {@code tokensValidAfterSql} (SQL expression, e.g. {@code now()}). */
    protected UUID createUser(String tokensValidAfterSql) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO users (id, email, email_verified_at, tokens_valid_after, terms_accepted_at, "
                + "terms_version, privacy_policy_version) VALUES (?, ?, now(), " + tokensValidAfterSql
                + ", now(), '2026-12-01', '2026-12-01')", id, "u" + id.toString().replace("-", "") + "@example.com");
        return id;
    }

    protected UUID createUser() {
        return createUser("now() - interval '1 hour'");
    }

    /**
     * Inserts a business with a random slug and {@code owner} as its member with role {@code owner} (release-1 §6.18
     * rule 2). Joins a surrounding transaction or runs in its own: the composite {@code businesses_slug_fk} is checked at
     * commit, after the slug row got its {@code business_id}. The slug has 8 random characters, so it is not «still random»
     * for PROFILE-02 rule 5 and setting a name does not regenerate it (PROFILE-02 tests create their own masters).
     */
    protected UUID createBusiness(UUID owner) {
        UUID business = UUID.randomUUID();
        String slug = "usta-" + business.toString().substring(0, 8);
        transactions.executeWithoutResult(status -> {
            jdbc.update("INSERT INTO business_slugs (slug, source) VALUES (?, 'random')", slug);
            jdbc.update("INSERT INTO businesses (id, slug) VALUES (?, ?)", business, slug);
            jdbc.update("UPDATE business_slugs SET business_id = ? WHERE slug = ?", business, slug);
            jdbc.update("INSERT INTO business_members (business_id, user_id, role) VALUES (?, ?, 'owner')", business, owner);
        });
        return business;
    }

    protected static String uniqueKey() {
        return UUID.randomUUID().toString();
    }
}
