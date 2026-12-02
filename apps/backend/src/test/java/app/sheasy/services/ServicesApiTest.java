package app.sheasy.services;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** SERVICE-01 acceptance criteria for {@code GET/POST /v1/services} and {@code PATCH/DELETE /v1/services/{serviceId}}. */
class ServicesApiTest extends IntegrationTest {

    private static final String URL = "/v1/services";
    private static final ObjectMapper JSON = new ObjectMapper();

    @Autowired
    JwtService jwtService;

    UUID business;
    String token;

    @BeforeEach
    void master() {
        UUID user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
    }

    // ───────────── helpers ─────────────

    static String body(String name, Object duration, Object price) {
        return "{\"name\":" + json(name) + ",\"durationMinutes\":" + duration + ",\"priceAmount\":" + price + "}";
    }

    static String json(Object value) {
        return JSON.valueToTree(value).toString();
    }

    MvcResult create(String bearer, String body) throws Exception {
        return mvc.perform(post(URL).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult create(String body) throws Exception {
        return create(token, body);
    }

    MvcResult update(String bearer, Object id, String body) throws Exception {
        return mvc.perform(patch(URL + "/" + id).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult update(Object id, String body) throws Exception {
        return update(token, id, body);
    }

    MvcResult remove(String bearer, Object id) throws Exception {
        return mvc.perform(delete(URL + "/" + id).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    MvcResult list(String bearer, String query) throws Exception {
        return mvc.perform(get(URL + query).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    JsonNode status(MvcResult result, int expected, String schema) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(expected);
        return SpecSchemaContract.assertConforms(schema, content);
    }

    /** 201 and a body that conforms to the {@code Service} schema. */
    JsonNode created(MvcResult result) throws Exception {
        return status(result, 201, "Service");
    }

    UUID createdId(String body) throws Exception {
        return UUID.fromString(created(create(body)).path("id").asText());
    }

    JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String field) throws Exception {
        JsonNode fields = error(result, 400, "VALIDATION_ERROR").path("details").path("fields");
        List<String> names = new ArrayList<>();
        fields.forEach(entry -> names.add(entry.path("field").asText()));
        assertThat(names).contains(field);
    }

    List<String> names(String bearer, String query) throws Exception {
        MvcResult result = list(bearer, query);
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode items = JSON.readTree(result.getResponse().getContentAsString()).path("items");
        List<String> names = new ArrayList<>();
        items.forEach(item -> {
            SpecSchemaContract.assertConforms("Service", item.toString());
            names.add(item.path("name").asText());
        });
        return names;
    }

    String otherMasterToken() {
        UUID other = createUser();
        createBusiness(other);
        return jwtService.issueAccessToken(other);
    }

    // ───────────── Validation ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"   ", "", " ", "     "})
    void blankNameIsRejected(String name) throws Exception {
        assertInvalid(create(body(name, 60, "\"10\"")), "name");
        assertInvalid(create("{\"durationMinutes\":60,\"priceAmount\":\"10\"}"), "name");
        assertInvalid(create("{\"name\":null,\"durationMinutes\":60,\"priceAmount\":\"10\"}"), "name");
    }

    @Test
    void nameLongerThanSixtyIsRejectedAndSixtyIsAccepted() throws Exception {
        assertInvalid(create(body("a".repeat(61), 60, "\"10\"")), "name");
        assertThat(created(create(body("a".repeat(60), 60, "\"10\""))).path("name").asText()).hasSize(60);
    }

    @Test
    void nameThatIsNotAStringIsRejected() throws Exception {
        assertInvalid(create("{\"name\":123,\"durationMinutes\":60,\"priceAmount\":\"10\"}"), "name");
        assertInvalid(create("{\"name\":[\"a\"],\"durationMinutes\":60,\"priceAmount\":\"10\"}"), "name");
    }

    @ParameterizedTest
    @ValueSource(strings = {"10", "481", "47", "14", "0", "-15", "500", "\"60\"", "60.0", "60.5", "null", "true", "[60]"})
    void durationOutsideTheRulesIsRejected(String duration) throws Exception {
        assertInvalid(create(body("Manikür", duration, "\"10\"")), "durationMinutes");
    }

    @Test
    void durationBoundariesAreAccepted() throws Exception {
        created(create(body("Min", 15, "\"1\"")));
        created(create(body("Max", 480, "\"1\"")));
        assertInvalid(create("{\"name\":\"No duration\",\"priceAmount\":\"1\"}"), "durationMinutes");
    }

    @ParameterizedTest
    @ValueSource(strings = {"\"10.555\"", "\"-1\"", "\"10001\"", "\"10000.01\"", "10", "10.5", "\"\"", "\"abc\"", "\"1,5\"",
            "\" 10\"", "\"10 \"", "\"10\\n\"", "\"100000\"", "\"10.\"", "\".5\"", "null", "true", "{}"})
    void priceOutsideTheRulesIsRejected(String price) throws Exception {
        assertInvalid(create(body("Manikür", 60, price)), "priceAmount");
    }

    @Test
    void priceBoundariesAreAcceptedWithTwoDecimals() throws Exception {
        assertThat(created(create(body("Free", 15, "\"0\""))).path("priceAmount").asText()).isEqualTo("0.00");
        assertThat(created(create(body("Top", 15, "\"10000\""))).path("priceAmount").asText()).isEqualTo("10000.00");
        assertThat(created(create(body("Cents", 15, "\"0.5\""))).path("priceAmount").asText()).isEqualTo("0.50");
        assertThat(created(create(body("Exact", 15, "\"99.99\""))).path("priceAmount").asText()).isEqualTo("99.99");
        assertInvalid(create("{\"name\":\"No price\",\"durationMinutes\":15}"), "priceAmount");
    }

    @Test
    void isActiveThatIsNotABooleanIsRejected() throws Exception {
        assertInvalid(create("{\"name\":\"A\",\"durationMinutes\":15,\"priceAmount\":\"1\",\"isActive\":\"yes\"}"), "isActive");
        assertInvalid(create("{\"name\":\"A\",\"durationMinutes\":15,\"priceAmount\":\"1\",\"isActive\":null}"), "isActive");
        UUID id = createdId(body("B", 15, "\"1\""));
        assertInvalid(update(id, "{\"isActive\":1}"), "isActive");
    }

    @Test
    void malformedBodyAndWrongShapeAreValidationErrorsNotServerErrors() throws Exception {
        for (String bad : List.of("", "{", "[]", "\"x\"", "null", "42")) {
            error(create(bad), 400, "VALIDATION_ERROR");
        }
        UUID id = createdId(body("A", 15, "\"1\""));
        for (String bad : List.of("{", "[]", "null")) {
            error(update(id, bad), 400, "VALIDATION_ERROR");
        }
    }

    @Test
    void patchValidatesOnlyTheSentPropertiesAndAppliesTheSameRules() throws Exception {
        UUID id = createdId(body("A", 60, "\"10\""));
        error(update(id, "{}"), 400, "VALIDATION_ERROR");
        assertInvalid(update(id, "{\"name\":\"  \"}"), "name");
        assertInvalid(update(id, "{\"name\":null}"), "name");
        assertInvalid(update(id, "{\"durationMinutes\":47}"), "durationMinutes");
        assertInvalid(update(id, "{\"priceAmount\":10}"), "priceAmount");
        assertInvalid(update(id, "{\"priceAmount\":\"10.555\"}"), "priceAmount");
        assertThat(names(token, "")).containsExactly("A");
    }

    @Test
    void invalidIdAndInvalidActiveFilterAreValidationErrors() throws Exception {
        error(update("not-a-uuid", "{\"name\":\"A\"}"), 400, "VALIDATION_ERROR");
        error(remove(token, "not-a-uuid"), 400, "VALIDATION_ERROR");
        error(list(token, "?active=maybe"), 400, "VALIDATION_ERROR");
    }

    // ───────────── Core logic ─────────────

    @Test
    void createWithIntegerPriceReturnsTwoDecimalsAznAndActive() throws Exception {
        JsonNode service = created(create(body("Manikür + Örtük", 90, "\"55\"")));

        assertThat(service.path("priceAmount").asText()).isEqualTo("55.00");
        assertThat(service.path("currency").asText()).isEqualTo("AZN");
        assertThat(service.path("isActive").asBoolean()).isTrue();
        assertThat(service.path("name").asText()).isEqualTo("Manikür + Örtük");
        assertThat(service.path("durationMinutes").asInt()).isEqualTo(90);
        assertThat(service.path("createdAt").asText()).isEqualTo(service.path("updatedAt").asText());
        assertThat(jdbc.queryForObject("SELECT price_amount::text FROM services WHERE id = ?::uuid", String.class,
                service.path("id").asText())).isEqualTo("55.00");
    }

    @Test
    void createWithIsActiveFalseIsStoredInactive() throws Exception {
        JsonNode service = created(create("{\"name\":\"Hidden\",\"durationMinutes\":30,\"priceAmount\":\"5\",\"isActive\":false}"));
        assertThat(service.path("isActive").asBoolean()).isFalse();
    }

    @Test
    void nameIsTrimmedAndWhitespaceCollapsedIncludingNbsp() throws Exception {
        assertThat(created(create(body("  Manikür   \t Örtük ", 90, "\"55\""))).path("name").asText())
                .isEqualTo("Manikür Örtük");
        // The normalized name is what the uniqueness check sees.
        error(create(body(" manikür   örtük", 90, "\"55\"")), 409, "SERVICE_NAME_EXISTS");
    }

    @Test
    void createWritesOneEventWithoutTheName() throws Exception {
        UUID id = UUID.fromString(created(create(body("Secret Name", 90, "\"55\""))).path("id").asText());

        List<String> rows = jdbc.query("SELECT event_type || '|' || entity_id || '|' || properties::text || '|' || business_id "
                + "FROM domain_events WHERE business_id = ? AND event_type LIKE 'service.%'", (rs, row) -> rs.getString(1), business);
        assertThat(rows).hasSize(1);
        String[] parts = rows.get(0).split("\\|");
        assertThat(parts[0]).isEqualTo("service.created");
        assertThat(parts[1]).isEqualTo(id.toString());
        JsonNode properties = JSON.readTree(parts[2]);
        assertThat(properties.size()).isEqualTo(2);
        assertThat(properties.path("durationMinutes").asInt()).isEqualTo(90);
        assertThat(properties.path("priceAmount").asText()).isEqualTo("55.00");
        assertThat(rows.get(0)).doesNotContain("Secret");
    }

    @Test
    void failedCreateWritesNoEvent() throws Exception {
        created(create(body("A", 15, "\"1\"")));
        error(create(body("a", 15, "\"1\"")), 409, "SERVICE_NAME_EXISTS");
        assertInvalid(create(body("B", 47, "\"1\"")), "durationMinutes");

        assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'service.created'",
                Integer.class, business)).isEqualTo(1);
    }

    @Test
    void listReturnsOwnNonDeletedServicesByCreationOrderAndActiveFilterExcludesInactive() throws Exception {
        UUID first = createdId(body("Zeta", 30, "\"10\""));
        clock.advance(Duration.ofSeconds(1));
        createdId(body("Alpha", 30, "\"10\""));
        clock.advance(Duration.ofSeconds(1));
        UUID third = createdId(body("Mid", 30, "\"10\""));
        ok(update(third, "{\"isActive\":false}"));

        assertThat(names(token, "")).containsExactly("Zeta", "Alpha", "Mid");
        assertThat(names(token, "?active=true")).containsExactly("Zeta", "Alpha");
        assertThat(names(token, "?active=false")).containsExactly("Zeta", "Alpha", "Mid");

        assertThat(remove(token, first).getResponse().getStatus()).isEqualTo(204);
        assertThat(names(token, "")).containsExactly("Alpha", "Mid");
    }

    @Test
    void emptyListIsAnEmptyItemsArray() throws Exception {
        assertThat(JSON.readTree(list(token, "").getResponse().getContentAsString()).path("items").isArray()).isTrue();
        assertThat(names(token, "")).isEmpty();
    }

    @Test
    void deletedServiceDisappearsAndItsNameCanBeReused() throws Exception {
        UUID id = createdId(body("Manikür", 60, "\"30\""));
        MvcResult deleted = remove(token, id);
        assertThat(deleted.getResponse().getStatus()).isEqualTo(204);
        assertThat(deleted.getResponse().getContentAsString()).isEmpty();

        assertThat(names(token, "")).isEmpty();
        assertThat(jdbc.queryForObject("SELECT deleted_at IS NOT NULL FROM services WHERE id = ?", Boolean.class, id)).isTrue();
        created(create(body("manikür", 60, "\"30\"")));
        assertThat(names(token, "")).containsExactly("manikür");
    }

    @Test
    void deletedServiceCannotBeDeletedOrUpdatedAgain() throws Exception {
        UUID id = createdId(body("A", 60, "\"30\""));
        remove(token, id);

        error(remove(token, id), 404, "NOT_FOUND");
        error(update(id, "{\"name\":\"B\"}"), 404, "NOT_FOUND");
    }

    @Test
    void patchChangesOnlyTheSentPropertiesAndBumpsUpdatedAt() throws Exception {
        JsonNode before = created(create(body("Manikür", 60, "\"30\"")));
        clock.advance(Duration.ofMinutes(1));

        JsonNode after = ok(update(before.path("id").asText(), "{\"priceAmount\":\"35.5\"}"));

        assertThat(after.path("priceAmount").asText()).isEqualTo("35.50");
        assertThat(after.path("name").asText()).isEqualTo("Manikür");
        assertThat(after.path("durationMinutes").asInt()).isEqualTo(60);
        assertThat(after.path("isActive").asBoolean()).isTrue();
        assertThat(after.path("createdAt")).isEqualTo(before.path("createdAt"));
        assertThat(after.path("updatedAt").asText()).isNotEqualTo(before.path("updatedAt").asText());

        JsonNode renamed = ok(update(before.path("id").asText(),
                "{\"name\":\"  Pedikür \",\"durationMinutes\":45,\"isActive\":false}"));
        assertThat(renamed.path("name").asText()).isEqualTo("Pedikür");
        assertThat(renamed.path("durationMinutes").asInt()).isEqualTo(45);
        assertThat(renamed.path("isActive").asBoolean()).isFalse();
        assertThat(renamed.path("priceAmount").asText()).isEqualTo("35.50");
    }

    JsonNode ok(MvcResult result) throws Exception {
        return status(result, 200, "Service");
    }

    @Test
    void priceEditDoesNotChangeAnExistingAppointment() throws Exception {
        UUID service = createdId(body("Manikür", 60, "\"30\""));
        UUID client = UUID.randomUUID();
        UUID appointment = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Aysel')", client, business);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, price_amount, "
                + "starts_at, ends_at, source) VALUES (?, ?, ?, ?, 'Manikür', 60, 30.00, '2027-01-10T10:00:00Z', "
                + "'2027-01-10T11:00:00Z', 'manual')", appointment, business, client, service);
        var before = jdbc.queryForMap("SELECT * FROM appointments WHERE id = ?", appointment);

        ok(update(service, "{\"priceAmount\":\"99\",\"name\":\"Other\",\"durationMinutes\":90}"));
        assertThat(jdbc.queryForMap("SELECT * FROM appointments WHERE id = ?", appointment)).isEqualTo(before);

        remove(token, service);
        assertThat(jdbc.queryForMap("SELECT * FROM appointments WHERE id = ?", appointment)).isEqualTo(before);
        assertThat(before).containsEntry("service_id", service).containsEntry("price_amount", new java.math.BigDecimal("30.00"));
    }

    // ───────────── Error handling ─────────────

    @Test
    void sameNameInAnotherCaseIsAConflict() throws Exception {
        created(create(body("Manikür", 60, "\"30\"")));

        JsonNode error = error(create(body("manikür", 30, "\"10\"")), 409, "SERVICE_NAME_EXISTS");
        assertThat(error.toString()).doesNotContain("manikür");
        error(create(body("MANIKÜR", 30, "\"10\"")), 409, "SERVICE_NAME_EXISTS");
        assertThat(names(token, "")).containsExactly("Manikür");
    }

    @Test
    void renameToAnotherServicesNameIsAConflictButChangingOwnCaseIsNot() throws Exception {
        UUID manicure = createdId(body("Manikür", 60, "\"30\""));
        createdId(body("Pedikür", 60, "\"30\""));

        error(update(manicure, "{\"name\":\"pedikür\"}"), 409, "SERVICE_NAME_EXISTS");
        assertThat(ok(update(manicure, "{\"name\":\"MANIKÜR\"}")).path("name").asText()).isEqualTo("MANIKÜR");
        assertThat(ok(update(manicure, "{\"name\":\"Manikür\"}")).path("name").asText()).isEqualTo("Manikür");
    }

    @Test
    void masterCanHaveMoreThanSixtyServices() throws Exception {
        for (int i = 0; i < 60; i++) {
            jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, ?, 30, 10)",
                    UUID.randomUUID(), business, "Service " + i);
        }

        created(create(body("Service 61", 30, "\"10\"")));
        assertThat(names(token, "")).hasSize(61);
    }

    @Test
    void parallelCreatesWithTheSameNameGiveOneCreatedAndOneConflict() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        CyclicBarrier barrier = new CyclicBarrier(2);
        List<Integer> statuses = new ArrayList<>();
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (String name : List.of("Manikür", "manikür")) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return create(body(name, 60, "\"30\""));
                }));
            }
            for (Future<MvcResult> future : futures) {
                MvcResult result = future.get(30, TimeUnit.SECONDS);
                statuses.add(result.getResponse().getStatus());
                if (result.getResponse().getStatus() == 409) {
                    error(result, 409, "SERVICE_NAME_EXISTS");
                }
            }
        } finally {
            pool.shutdownNow();
        }

        assertThat(statuses).containsExactlyInAnyOrder(201, 409);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM services WHERE business_id = ?", Integer.class, business)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'service.created'",
                Integer.class, business)).isEqualTo(1);
    }

    // ───────────── Security ─────────────

    @Test
    void anotherMastersServiceIsNotFoundAndStaysUntouched() throws Exception {
        UUID mine = createdId(body("Manikür", 60, "\"30\""));
        String other = otherMasterToken();

        error(update(other, mine, "{\"priceAmount\":\"1\"}"), 404, "NOT_FOUND");
        error(update(other, mine, "{\"name\":\"Hacked\"}"), 404, "NOT_FOUND");
        error(remove(other, mine), 404, "NOT_FOUND");
        error(update(other, UUID.randomUUID(), "{\"name\":\"X\"}"), 404, "NOT_FOUND");

        JsonNode service = JSON.readTree(list(token, "").getResponse().getContentAsString()).path("items").get(0);
        assertThat(service.path("name").asText()).isEqualTo("Manikür");
        assertThat(service.path("priceAmount").asText()).isEqualTo("30.00");
        assertThat(jdbc.queryForObject("SELECT deleted_at IS NULL FROM services WHERE id = ?", Boolean.class, mine)).isTrue();
    }

    @Test
    void listsAreScopedToTheCallersBusinessAndNamesAreUniquePerMaster() throws Exception {
        String other = otherMasterToken();
        created(create(body("Manikür", 60, "\"30\"")));
        created(create(other, body("Manikür", 45, "\"20\"")));
        created(create(other, body("Only theirs", 45, "\"20\"")));

        assertThat(names(token, "")).containsExactly("Manikür");
        assertThat(names(other, "")).containsExactly("Manikür", "Only theirs");
        assertThat(names(other, "?active=true")).containsExactly("Manikür", "Only theirs");
    }

    @Test
    void endpointsRequireAuthentication() throws Exception {
        for (MvcResult result : List.of(
                mvc.perform(get(URL)).andReturn(),
                mvc.perform(post(URL).contentType(MediaType.APPLICATION_JSON).content(body("A", 15, "\"1\""))).andReturn(),
                mvc.perform(patch(URL + "/" + UUID.randomUUID()).contentType(MediaType.APPLICATION_JSON).content("{\"name\":\"A\"}")).andReturn(),
                mvc.perform(delete(URL + "/" + UUID.randomUUID())).andReturn())) {
            error(result, 401, "UNAUTHORIZED");
        }
    }
}
