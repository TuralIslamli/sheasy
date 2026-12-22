package app.sheasy.services;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/** FB-05 rule 7 (AC13b) and D-107 rule 15 at the SQL level. */
class ServiceRepositoryTest extends IntegrationTest {

    @Autowired
    ServiceRepository repository;

    @Test
    void findIdByNameIsEmptyForNoRowsAndCaseInsensitiveOtherwise() {
        UUID business = createBusiness(createUser("now()"));
        assertThat(repository.findIdByName(business, "Yoxdur")).isEmpty();

        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, 'Manikür', 30, 5)",
                id, business);
        assertThat(repository.findIdByName(business, "MANIKÜR")).contains(id);
        assertThat(repository.findIdByName(createBusiness(createUser("now()")), "Manikür")).isEmpty();
    }
}
