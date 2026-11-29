package app.sheasy.event;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.transaction.IllegalTransactionStateException;
import org.springframework.transaction.support.TransactionTemplate;

/** PROFILE-06 AC and rule 9: events are written in the caller's transaction and only from the catalog of data-models §13. */
class DomainEventPublisherTest extends IntegrationTest {

    @Autowired
    DomainEventPublisher publisher;

    @Autowired
    TransactionTemplate tx;

    @Test
    void eventIsStoredInTheCallersTransaction() {
        UUID user = createUser();
        UUID business = createBusiness(user);
        UUID appointment = UUID.randomUUID();

        tx.executeWithoutResult(status -> publisher.publish(business, user, "appointment.status_changed", appointment,
                Map.of("from", "scheduled", "to", "completed", "source", "manual")));

        Map<String, Object> row = jdbc.queryForMap("SELECT actor_user_id, event_type, entity_id, properties::text AS properties, "
                + "schema_version FROM domain_events WHERE business_id = ?", business);
        assertThat(row).containsEntry("actor_user_id", user).containsEntry("event_type", "appointment.status_changed")
                .containsEntry("entity_id", appointment).containsEntry("schema_version", 1);
        assertThat(jdbc.queryForObject("SELECT properties = '{\"from\":\"scheduled\",\"to\":\"completed\",\"source\":\"manual\"}'::jsonb "
                + "FROM domain_events WHERE business_id = ?", Boolean.class, business)).isTrue();
    }

    @Test
    void publicActionHasNoActorAndEmptyPropertiesAreAllowed() {
        UUID business = createBusiness(createUser());
        tx.executeWithoutResult(status -> {
            publisher.publish(business, null, "booking.created", UUID.randomUUID(),
                    Map.of("source", "online", "durationMinutes", 30, "leadTimeMinutes", 1440));
            publisher.publish(business, null, "slug.changed", null, Map.of());
        });
        assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND actor_user_id IS NULL",
                Integer.class, business)).isEqualTo(2);
    }

    @Test
    void rolledBackTransactionLeavesNoEvent() {
        UUID business = createBusiness(createUser());
        tx.executeWithoutResult(status -> {
            publisher.publish(business, null, "onboarding.completed", null, Map.of());
            status.setRollbackOnly();
        });
        assertThat(count(business)).isZero();
    }

    @Test
    void publishingOutsideATransactionFails() {
        UUID business = createBusiness(createUser());
        assertThatThrownBy(() -> publisher.publish(business, null, "onboarding.completed", null, Map.of()))
                .isInstanceOf(IllegalTransactionStateException.class);
        assertThat(count(business)).isZero();
    }

    @Test
    void propertyKeyOutsideTheAllowListFails() {
        UUID business = createBusiness(createUser());
        assertThatThrownBy(() -> tx.executeWithoutResult(status -> publisher.publish(business, null, "booking.created",
                UUID.randomUUID(), Map.of("source", "online", "clientName", "AyselMarkerE1"))))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("clientName")
                .hasMessageNotContaining("AyselMarkerE1");
        assertThat(count(business)).isZero();
    }

    @Test
    void unknownEventTypeFails() {
        UUID business = createBusiness(createUser());
        assertThatThrownBy(() -> tx.executeWithoutResult(status -> publisher.publish(business, null, "client.created", null, Map.of())))
                .isInstanceOf(IllegalArgumentException.class);
        assertThat(count(business)).isZero();
    }

    /** Leyla PROFILE-06 F-4: values are checked too (type and format); the message never carries the value. */
    @Test
    void propertyValueOfWrongTypeOrFormatFails() {
        UUID business = createBusiness(createUser());
        List<Map<String, Object>> invalid = List.of(
                Map.of("method", "aynur@gmail.com"),
                Map.of("method", "EMAIL"),
                Map.of("method", 1));
        for (Map<String, Object> properties : invalid) {
            assertThatThrownBy(() -> tx.executeWithoutResult(status -> publisher.publish(business, null, "account.created",
                    null, properties)))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("method")
                    .hasMessageNotContaining("aynur");
        }
        assertThatThrownBy(() -> tx.executeWithoutResult(status -> publisher.publish(business, null, "user.signed_in", null,
                Map.of("method", "email", "isNewUser", "true"))))
                .isInstanceOf(IllegalArgumentException.class).hasMessageContaining("isNewUser");
        assertThatThrownBy(() -> tx.executeWithoutResult(status -> publisher.publish(business, null, "service.created",
                UUID.randomUUID(), Map.of("durationMinutes", 30, "priceAmount", "AyselMarkerE2"))))
                .isInstanceOf(IllegalArgumentException.class).hasMessageNotContaining("AyselMarkerE2");
        assertThat(count(business)).isZero();
    }

    @Test
    void validValuesOfAuthEventsAreAccepted() {
        UUID business = createBusiness(createUser());
        tx.executeWithoutResult(status -> {
            for (String method : new String[] {"email", "google", "apple"}) {
                publisher.publish(business, null, "account.created", null, Map.of("method", method));
                publisher.publish(business, null, "user.signed_in", null, Map.of("method", method, "isNewUser", false));
            }
            publisher.publish(business, null, "service.created", UUID.randomUUID(),
                    Map.of("durationMinutes", 30, "priceAmount", "30.00"));
        });
        assertThat(count(business)).isEqualTo(7);
    }

    /** The code catalog equals the table "Catalog R1" in specs/data-models.md §13 (types and property keys). */
    @Test
    void catalogMatchesDataModels() throws IOException {
        Map<String, Set<String>> keys = new HashMap<>();
        DomainEventPublisher.CATALOG.forEach((type, rules) -> keys.put(type, rules.keySet()));
        assertThat(keys).isEqualTo(specCatalog()).hasSize(10);
    }

    private static Map<String, Set<String>> specCatalog() throws IOException {
        Path dataModels = ErrorResponseContract.specPath().resolveSibling("data-models.md");
        List<String> lines = Files.readAllLines(dataModels);
        int start = lines.indexOf(lines.stream().filter(l -> l.startsWith("Catalog R1")).findFirst().orElseThrow());
        Pattern row = Pattern.compile("^\\| `([a-z_.]+)` \\|[^|]*\\|[^|]*\\| `\\{(.*?)}` \\|");
        Pattern key = Pattern.compile("([A-Za-z]+):");
        Map<String, Set<String>> catalog = new HashMap<>();
        for (String line : lines.subList(start, lines.size())) {
            if (line.startsWith("## ")) {
                break;
            }
            Matcher m = row.matcher(line);
            if (m.find()) {
                Set<String> keys = new LinkedHashSet<>();
                Matcher k = key.matcher(m.group(2));
                while (k.find()) {
                    keys.add(k.group(1));
                }
                catalog.put(m.group(1), keys);
            }
        }
        return catalog;
    }

    private int count(UUID business) {
        return jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ?", Integer.class, business);
    }
}
