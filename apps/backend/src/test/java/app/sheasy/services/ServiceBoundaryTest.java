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
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** QA boundary cases for SERVICE-01 (docs/qa/SERVICE-01-qa.md), on top of {@link ServicesApiTest}. */
class ServiceBoundaryTest extends IntegrationTest {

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

    static String body(String name, Object duration, String price) {
        return "{\"name\":" + JSON.valueToTree(name) + ",\"durationMinutes\":" + duration + ",\"priceAmount\":" + price + "}";
    }

    MvcResult create(String body) throws Exception {
        return mvc.perform(post(URL).header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult update(UUID id, String body) throws Exception {
        return mvc.perform(patch(URL + "/" + id).header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult remove(UUID id) throws Exception {
        return mvc.perform(delete(URL + "/" + id).header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
    }

    JsonNode expect(MvcResult result, int status) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        return SpecSchemaContract.assertConforms("Service", content);
    }

    UUID createdId(String body) throws Exception {
        return UUID.fromString(expect(create(body), 201).path("id").asText());
    }

    JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        assertThat(content).doesNotContain("Exception", "app.sheasy", "jackson", "\tat ", "SQL", "services_business_name_uq");
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String field, String code) throws Exception {
        JsonNode fields = error(result, 400, "VALIDATION_ERROR").path("details").path("fields");
        List<String> entries = new ArrayList<>();
        fields.forEach(entry -> entries.add(entry.path("field").asText() + ":" + entry.path("code").asText()));
        assertThat(entries).contains(field + ":" + code);
    }

    int rows() {
        return jdbc.queryForObject("SELECT count(*) FROM services WHERE business_id = ?", Integer.class, business);
    }

    List<String> listIds() throws Exception {
        MvcResult result = mvc.perform(get(URL).header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
        List<String> ids = new ArrayList<>();
        JSON.readTree(result.getResponse().getContentAsString()).path("items").forEach(item -> ids.add(item.path("id").asText()));
        return ids;
    }

    // ───────────── name ─────────────

    @Test
    void nameOfExactlyOneCharacterIsAccepted() throws Exception {
        assertThat(expect(create(body("A", 15, "\"1\"")), 201).path("name").asText()).isEqualTo("A");
        assertThat(expect(create(body("  ə  ", 15, "\"1\"")), 201).path("name").asText()).isEqualTo("ə");
    }

    @Test
    void sixtyAzerbaijaniLettersAreAcceptedAndSixtyOneAreNot() throws Exception {
        String sixty = "əğşçöüıİ".repeat(7) + "əğşç";
        assertThat(sixty.codePointCount(0, sixty.length())).isEqualTo(60);
        assertThat(expect(create(body(sixty, 15, "\"1\"")), 201).path("name").asText()).isEqualTo(sixty);
        assertThat(jdbc.queryForObject("SELECT name FROM services WHERE business_id = ?", String.class, business)).isEqualTo(sixty);

        assertInvalid(create(body(sixty + "ş", 15, "\"1\"")), "name", "too_long");
        assertThat(rows()).isEqualTo(1);
    }

    @Test
    void azerbaijaniLettersAreStoredAsSent() throws Exception {
        String name = "Saç kəsimi + Ğ Ş Ç Ö Ü ı İ";
        assertThat(expect(create(body(name, 45, "\"20\"")), 201).path("name").asText()).isEqualTo(name);
    }

    // ───────────── price ─────────────

    @ParameterizedTest
    @CsvSource({"0,0.00", "0.0,0.00", "0.00,0.00", "10000,10000.00", "10000.00,10000.00", "10000.0,10000.00",
            "00055,55.00", "5.5,5.50", "9999.99,9999.99"})
    void priceAtTheBoundariesIsAcceptedAndReturnedWithTwoDecimals(String sent, String returned) throws Exception {
        JsonNode service = expect(create(body("S", 15, "\"" + sent + "\"")), 201);
        assertThat(service.path("priceAmount").asText()).isEqualTo(returned);
        assertThat(jdbc.queryForObject("SELECT price_amount::text FROM services WHERE id = ?::uuid", String.class,
                service.path("id").asText())).isEqualTo(returned);
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {"10000.01|max", "10001|max", "99999|max", "99999.99|max", ".5|pattern",
            "5.|pattern", "' 5'|pattern", "'5 '|pattern", "-0|pattern", "+5|pattern", "1e2|pattern", "５|pattern", "٥|pattern"})
    void priceOutsideTheRulesIsRejectedWithItsCode(String sent, String code) throws Exception {
        assertInvalid(create(body("S", 15, "\"" + sent + "\"")), "priceAmount", code);
        assertThat(rows()).isZero();
    }

    // ───────────── duration ─────────────

    @ParameterizedTest
    @CsvSource({"15,", "480,", "20,", "475,", "14,min", "481,max", "16,format", "479,format", "2147483648,format",
            "1e2,format", "-5,min"})
    void durationBoundaries(String sent, String code) throws Exception {
        MvcResult result = create(body("S", sent, "\"1\""));
        if (code == null) {
            assertThat(expect(result, 201).path("durationMinutes").asInt()).isEqualTo(Integer.parseInt(sent));
        } else {
            assertInvalid(result, "durationMinutes", code);
        }
    }

    // ───────────── PATCH ─────────────

    @Test
    void patchWithOnlyIsActiveChangesNothingElse() throws Exception {
        JsonNode before = expect(create(body("Manikür", 60, "\"30\"")), 201);
        UUID id = UUID.fromString(before.path("id").asText());
        clock.advance(Duration.ofMinutes(1));

        JsonNode off = expect(update(id, "{\"isActive\":false}"), 200);
        assertThat(off.path("isActive").asBoolean()).isFalse();
        for (String field : List.of("id", "name", "durationMinutes", "priceAmount", "currency", "createdAt")) {
            assertThat(off.path(field)).as(field).isEqualTo(before.path(field));
        }
        assertThat(off.path("updatedAt")).isNotEqualTo(before.path("updatedAt"));

        assertThat(expect(update(id, "{\"isActive\":true}"), 200).path("isActive").asBoolean()).isTrue();
    }

    @Test
    void patchThatOnlyChangesTheCaseOfTheOwnNameSucceeds() throws Exception {
        UUID id = createdId(body("saç kəsimi", 30, "\"10\""));
        assertThat(expect(update(id, "{\"name\":\"SAÇ KƏSİMİ\"}"), 200).path("name").asText()).isEqualTo("SAÇ KƏSİMİ");
        assertThat(expect(update(id, "{\"name\":\"Saç kəsimi\"}"), 200).path("name").asText()).isEqualTo("Saç kəsimi");
        assertThat(expect(update(id, "{\"name\":\"Saç kəsimi\"}"), 200).path("name").asText()).isEqualTo("Saç kəsimi");
        assertThat(rows()).isEqualTo(1);
    }

    @Test
    void patchOfANameToAnotherOnlyByCaseIsAConflictAndChangesNothing() throws Exception {
        UUID first = createdId(body("Manikür", 30, "\"10\""));
        createdId(body("Pedikür", 30, "\"10\""));
        error(update(first, "{\"name\":\"PEDIKÜR\",\"priceAmount\":\"99\"}"), 409, "SERVICE_NAME_EXISTS");
        assertThat(jdbc.queryForObject("SELECT name || '|' || price_amount FROM services WHERE id = ?", String.class, first))
                .isEqualTo("Manikür|10.00");
    }

    // ───────────── DELETE ─────────────

    @Test
    void deleteOfAnAlreadyDeletedServiceIsNotFoundAndKeepsTheFirstDeletionTime() throws Exception {
        UUID id = createdId(body("A", 30, "\"10\""));
        assertThat(remove(id).getResponse().getStatus()).isEqualTo(204);
        Object deletedAt = jdbc.queryForObject("SELECT deleted_at FROM services WHERE id = ?", Object.class, id);
        clock.advance(Duration.ofMinutes(5));

        error(remove(id), 404, "NOT_FOUND");
        assertThat(jdbc.queryForObject("SELECT deleted_at FROM services WHERE id = ?", Object.class, id)).isEqualTo(deletedAt);
        error(remove(UUID.randomUUID()), 404, "NOT_FOUND");
    }

    // ───────────── list order ─────────────

    @Test
    void servicesWithTheSameCreatedAtAreListedInAStableOrder() throws Exception {
        List<String> created = new ArrayList<>();
        for (String name : List.of("C", "A", "B", "E", "D")) {
            created.add(createdId(body(name, 30, "\"10\"")).toString());
        }
        // The test clock keeps running, so put all five on one instant (e.g. a batch import or the same millisecond).
        jdbc.update("UPDATE services SET created_at = '2026-12-01T09:00:00+04:00' WHERE business_id = ?", business);
        assertThat(jdbc.queryForObject("SELECT count(DISTINCT created_at) FROM services WHERE business_id = ?", Integer.class,
                business)).isEqualTo(1);

        List<String> first = listIds();
        assertThat(first).containsExactlyInAnyOrderElementsOf(created);
        // Observed tie-break: ORDER BY created_at, id. Not creation order; the spec does not define the tie.
        assertThat(first).isEqualTo(created.stream().sorted().toList());
        for (int i = 0; i < 3; i++) {
            assertThat(listIds()).isEqualTo(first);
        }

        clock.advance(Duration.ofSeconds(1));
        String later = createdId(body("0 later", 30, "\"10\"")).toString();
        assertThat(listIds()).last().isEqualTo(later);
    }

    // ───────────── case-insensitive uniqueness: Azerbaijani İ/ı (unique index on lower(name)) ─────────────

    /** Records what PostgreSQL on the CI image does with İ/ı; asserts nothing about Azerbaijani rules. */
    @Test
    void probeLowerOfDottedAndDotlessI() {
        String probe = jdbc.queryForObject("SELECT datcollate || ' / ' || datctype || ' | ' || version() || ' | '"
                + " || lower('MANİKÜR') || ' | ' || lower('Iş') || ' | ' || lower('ış') || ' | ' || lower('İş')"
                + " FROM pg_database WHERE datname = current_database()", String.class);
        System.out.println("QA-PROBE SERVICE-01 lower(): " + probe);
        assertThat(probe).isNotBlank();
    }

    @Test
    void dottedCapitalIIsTheSameNameAsLowercaseI() throws Exception {
        expect(create(body("Manikür", 60, "\"30\"")), 201);
        error(create(body("MANİKÜR", 60, "\"30\"")), 409, "SERVICE_NAME_EXISTS");
        assertThat(rows()).isEqualTo(1);
    }

    /**
     * In Azerbaijani the capital of ı is I, so «Iş» and «ış» are one name. Reproduces QA defect SERVICE-01 D1: CI run
     * 46834193495 got 201 for «ış» after «Iş» (PostgreSQL lower('Iş') = 'iş', not 'ış'). Fixed by az_fold (TECH-07).
     */
    @Test
    void dotlessCapitalIIsTheSameNameAsDotlessLowercaseI() throws Exception {
        expect(create(body("Iş", 60, "\"30\"")), 201);
        error(create(body("ış", 60, "\"30\"")), 409, "SERVICE_NAME_EXISTS");
        assertThat(rows()).isEqualTo(1);
    }

    /** D-70: one name regardless of case and Azerbaijani letters — I/İ/ı/i, ə, ş, ç, ğ, ö, ü fold to Latin. */
    @ParameterizedTest
    @CsvSource({"İş,ış", "iş,Iş", "ış,İŞ", "Ədəb,edeb", "Şam,sam", "Çay,CAY", "Dağ,dag", "Öz,oz", "Üz,uz",
            "Məmmədova Ülkər,MEMMEDOVA ULKER"})
    void namesThatDifferOnlyInAzerbaijaniLettersOrCaseConflict(String first, String second) throws Exception {
        expect(create(body(first, 60, "\"30\"")), 201);
        error(create(body(second, 60, "\"30\"")), 409, "SERVICE_NAME_EXISTS");
        assertThat(rows()).isEqualTo(1);
    }

    @Test
    void renamingToAFoldedDuplicateConflicts() throws Exception {
        expect(create(body("Qaş", 60, "\"30\"")), 201);
        UUID other = createdId(body("Kirpik", 60, "\"30\""));
        error(update(other, "{\"name\":\"qas\"}"), 409, "SERVICE_NAME_EXISTS");
    }

    /** TECH-07 QA: Cyrillic still conflicts by case only; AZ and Cyrillic spellings are different names. */
    @Test
    void cyrillicNamesConflictByCaseOnly() throws Exception {
        expect(create(body("Маникюр", 60, "\"30\"")), 201);
        error(create(body("МАНИКЮР", 60, "\"30\"")), 409, "SERVICE_NAME_EXISTS");
        expect(create(body("Manikür", 60, "\"30\"")), 201);
        assertThat(rows()).isEqualTo(2);
    }

    /** TECH-07 QA: % and _ are ordinary characters for uniqueness (no LIKE semantics). */
    @Test
    void percentAndUnderscoreInNamesAreLiteral() throws Exception {
        expect(create(body("Endirim 50%", 60, "\"30\"")), 201);
        error(create(body("ENDİRİM 50%", 60, "\"30\"")), 409, "SERVICE_NAME_EXISTS");
        expect(create(body("Endirim 500", 60, "\"30\"")), 201);
        expect(create(body("a_b", 60, "\"30\"")), 201);
        expect(create(body("axb", 60, "\"30\"")), 201);
    }

    @Test
    void renamingOwnNameToAFoldedVariantSucceeds() throws Exception {
        UUID id = createdId(body("Qaş", 60, "\"30\""));
        assertThat(expect(update(id, "{\"name\":\"QAS\"}"), 200).path("name").asText()).isEqualTo("QAS");
        assertThat(expect(update(id, "{\"name\":\"qaş\"}"), 200).path("name").asText()).isEqualTo("qaş");
    }

    /** TECH-07 QA: a deleted service does not block its folded name; the new live one does. */
    @Test
    void deletedServiceDoesNotBlockItsFoldedName() throws Exception {
        UUID old = createdId(body("Qaş", 60, "\"30\""));
        assertThat(remove(old).getResponse().getStatus()).isEqualTo(204);
        UUID renamed = createdId(body("Kirpik", 60, "\"30\""));

        expect(create(body("qas", 60, "\"30\"")), 201);
        error(create(body("QAŞ", 60, "\"30\"")), 409, "SERVICE_NAME_EXISTS");
        error(update(renamed, "{\"name\":\"Qaş\"}"), 409, "SERVICE_NAME_EXISTS");
        assertThat(rows()).isEqualTo(3);
    }
}
