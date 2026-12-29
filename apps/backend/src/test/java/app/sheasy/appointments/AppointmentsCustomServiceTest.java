package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** FB-05: a custom service («Başqa xidmət») of {@code POST /v1/appointments} is found or created in the services of the business. */
class AppointmentsCustomServiceTest extends AppointmentsTestBase {

    private static String custom(String name, int minutes, String price, Instant at) {
        return "{\"client\":{\"name\":\"Aysel\"},\"serviceName\":" + json(name) + ",\"durationMinutes\":" + minutes
                + (price == null ? "" : ",\"priceAmount\":\"" + price + "\"") + ",\"startsAt\":\"" + at + "\"}";
    }

    private int services() {
        return count("SELECT count(*) FROM services WHERE business_id = ?", business);
    }

    private int serviceCreatedEvents() {
        return count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'service.created'", business);
    }

    @Test
    void aNewServiceIsCreatedLastInTheListAndLinked() throws Exception {
        service(business, "Əvvəlki", 30, "5.00");

        JsonNode created = appointment(create(custom("Saç boyama", 120, "80", slot(Duration.ofDays(3)))), 201);

        JsonNode items = JSON.readTree(send(get("/v1/services"), token).getResponse().getContentAsString()).path("items");
        JsonNode last = items.get(items.size() - 1);
        assertThat(items).hasSize(2);
        assertThat(created.path("serviceId").asText()).isEqualTo(last.path("id").asText());
        assertThat(last.path("name").asText()).isEqualTo("Saç boyama");
        assertThat(last.path("durationMinutes").asInt()).isEqualTo(120);
        assertThat(last.path("priceAmount").asText()).isEqualTo("80.00");
        assertThat(last.path("isActive").asBoolean()).isTrue();
        assertThat(last.path("publicVisible").asBoolean()).isFalse();
    }

    @Test
    void linkingAVisibleServiceKeepsItVisible() throws Exception {
        UUID visible = service(business, "Manikür", 60, "30.00");

        JsonNode created = appointment(create(custom("manikür", 60, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isEqualTo(visible.toString());
        assertThat(count("SELECT count(*) FROM services WHERE id = ? AND public_visible", visible)).isEqualTo(1);
    }

    @Test
    void withoutPriceTheNewServiceCostsZero() throws Exception {
        appointment(create(custom("Saç boyama", 60, null, slot(Duration.ofDays(3)))), 201);

        assertThat(count("SELECT count(*) FROM services WHERE business_id = ? AND price_amount = 0", business)).isEqualTo(1);
    }

    @ParameterizedTest
    @ValueSource(strings = {"manikür", "  Manikür  ", "Manikür\u00A0", "MANIKÜR"})
    void aServiceWithTheSameNameIsLinkedAndNotChanged(String sent) throws Exception {
        UUID existing = service(business, "Manikür", 60, "30.00");

        JsonNode created = appointment(create(custom(sent, 90, "45", slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isEqualTo(existing.toString());
        assertThat(created.path("durationMinutes").asInt()).isEqualTo(90);
        assertThat(created.path("priceAmount").asText()).isEqualTo("45.00");
        assertThat(services()).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM services WHERE id = ? AND duration_minutes = 60 AND price_amount = 30", existing)).isEqualTo(1);
        assertThat(serviceCreatedEvents()).isZero();
    }

    @Test
    void anInactiveServiceIsLinkedAndStaysInactive() throws Exception {
        UUID inactive = service(business, "Eski", 30, "10.00", false, false);

        JsonNode created = appointment(create(custom("eski", 30, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isEqualTo(inactive.toString());
        assertThat(services()).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM services WHERE id = ? AND NOT is_active", inactive)).isEqualTo(1);
    }

    @Test
    void aDeletedServiceIsNotReused() throws Exception {
        UUID deleted = service(business, "Silinmiş", 30, "10.00", true, true);

        JsonNode created = appointment(create(custom("Silinmiş", 30, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isNotEqualTo(deleted.toString());
        assertThat(count("SELECT count(*) FROM services WHERE business_id = ? AND deleted_at IS NULL AND name = 'Silinmiş'", business)).isEqualTo(1);
    }

    @Test
    void aServiceOfAnotherBusinessIsNeverMatched() throws Exception {
        UUID foreign = service(otherBusiness, "Pedikür", 60, "20.00");

        JsonNode created = appointment(create(custom("Pedikür", 60, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isNotEqualTo(foreign.toString());
        assertThat(services()).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM services WHERE business_id = ?", otherBusiness)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM services WHERE id = ? AND price_amount = 20", foreign)).isEqualTo(1);
    }

    @ParameterizedTest
    @ValueSource(ints = {5, 10, 485})
    void aDurationOutsideTheServiceRangeSavesNoService(int minutes) throws Exception {
        JsonNode created = appointment(create(custom("Qısa", minutes, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").isNull()).isTrue();
        assertThat(services()).isZero();
        assertThat(serviceCreatedEvents()).isZero();
    }

    @ParameterizedTest
    @ValueSource(ints = {15, 480})
    void theServiceRangeBoundsCreateTheService(int minutes) throws Exception {
        appointment(create(custom("Sərhəd", minutes, null, slot(Duration.ofDays(3)))), 201);

        assertThat(count("SELECT count(*) FROM services WHERE business_id = ? AND duration_minutes = ?", business, minutes)).isEqualTo(1);
    }

    @Test
    void anExistingServiceIdCreatesAndChangesNothing() throws Exception {
        UUID existing = service(business, "Pedikür", 60, "45.00");
        String head = "{\"client\":{\"name\":\"Aysel\"},\"serviceId\":\"" + existing + "\",";

        appointment(create(head + "\"startsAt\":\"" + slot(Duration.ofDays(3)) + "\"}"), 201);
        appointment(create(head + "\"serviceName\":\"Başqa ad\",\"startsAt\":\"" + slot(Duration.ofDays(4)) + "\"}"), 201);

        assertThat(services()).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM services WHERE id = ? AND name = 'Pedikür' AND price_amount = 45", existing)).isEqualTo(1);
        assertThat(serviceCreatedEvents()).isZero();
    }

    @Test
    void oneEventWithoutTheNameIsWrittenForACreatedService() throws Exception {
        String id = appointment(create(custom("Saç boyama", 120, "80", slot(Duration.ofDays(3)))), 201).path("serviceId").asText();

        List<Map<String, Object>> events = jdbc.queryForList("SELECT entity_id::text AS entity_id, properties::text AS properties "
                + "FROM domain_events WHERE business_id = ? AND event_type = 'service.created'", business);
        assertThat(events).hasSize(1);
        assertThat(events.get(0).get("entity_id")).isEqualTo(id);
        assertThat(JSON.readTree((String) events.get(0).get("properties")))
                .isEqualTo(JSON.readTree("{\"durationMinutes\":120,\"priceAmount\":\"80.00\"}"));
    }

    @Test
    void anOverlapSavesNoServiceUntilItIsAllowed() throws Exception {
        Instant at = slot(Duration.ofDays(3));
        appointment(create(body(at)), 201);
        int before = services();

        error(create(custom("Yeni xidmət", 60, null, at)), 409, "APPOINTMENT_OVERLAP");
        assertThat(services()).isEqualTo(before);

        appointment(create(with(custom("Yeni xidmət", 60, null, at), "\"allowOverlap\":true")), 201);
        assertThat(services()).isEqualTo(before + 1);
    }

    @Test
    void validationAndUnknownClientSaveNoService() throws Exception {
        String noStart = "{\"client\":{\"name\":\"Aysel\"},\"serviceName\":\"Yeni\",\"durationMinutes\":60}";
        String unknownClient = "{\"clientId\":\"" + client(otherBusiness, "Yad", null) + "\",\"serviceName\":\"Yeni\",\"durationMinutes\":60,"
                + "\"startsAt\":\"" + slot(Duration.ofDays(3)) + "\"}";

        assertInvalid(create(noStart), "startsAt");
        error(create(unknownClient), 404, "CLIENT_NOT_FOUND");

        assertThat(services()).isZero();
        assertThat(serviceCreatedEvents()).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"ŞƏKƏR ÇÖĞ", "şəkər  çöğ", " Şəkər\u00A0Çöğ "})
    void azerbaijaniLettersAndInnerSpacesMatchCaseInsensitively(String sent) throws Exception {
        UUID existing = service(business, "Şəkər Çöğ", 60, "30.00");

        JsonNode created = appointment(create(custom(sent, 60, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isEqualTo(existing.toString());
        assertThat(services()).isEqualTo(1);
    }

    /** AUD-03: FB-05 matches by az_fold (TECH-07 V6 index), so «Manikur» is the existing «Manikür» — one service, no 500. */
    @ParameterizedTest
    @ValueSource(strings = {"Manikur", "MANIKUR", "Şeker coğ"})
    void latinTypedAzerbaijaniLettersLinkTheExistingService(String sent) throws Exception {
        UUID manikur = service(business, "Manikür", 60, "30.00");
        UUID seker = service(business, "Şəkər Çöğ", 60, "30.00");

        JsonNode created = appointment(create(custom(sent, 60, null, slot(Duration.ofDays(3)))), 201);

        assertThat(created.path("serviceId").asText()).isEqualTo((sent.startsWith("M") ? manikur : seker).toString());
        assertThat(services()).isEqualTo(2);
        assertThat(serviceCreatedEvents()).isZero();
    }

    @Test
    void editingAnAppointmentToACustomServiceSavesNoService() throws Exception {
        UUID existing = service(business, "Pedikür", 60, "45.00");
        String id = appointment(create("{\"client\":{\"name\":\"Aysel\"},\"serviceId\":\"" + existing + "\",\"startsAt\":\""
                + slot(Duration.ofDays(3)) + "\"}"), 201).path("id").asText();

        JsonNode edited = appointment(edit(id, "{\"serviceId\":null,\"serviceName\":\"Yeni ad\",\"durationMinutes\":60}"), 200);

        assertThat(edited.path("serviceId").isNull()).isTrue();
        assertThat(edited.path("serviceName").asText()).isEqualTo("Yeni ad");
        assertThat(services()).isEqualTo(1);
        assertThat(serviceCreatedEvents()).isZero();
    }
}
