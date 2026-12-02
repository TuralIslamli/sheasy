package app.sheasy.clients;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Disabled;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** CLIENT-01 acceptance criteria for the four client endpoints (clients and appointments are inserted directly). */
class ClientsApiTest extends ClientsTestBase {

    private static final String URL = "/v1/clients";
    private static final ObjectMapper JSON = new ObjectMapper();

    // ───────────── helpers ─────────────

    MvcResult send(MockHttpServletRequestBuilder request, String bearer) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    MvcResult list(String bearer, String... params) throws Exception {
        MockHttpServletRequestBuilder request = get(URL);
        for (int i = 0; i < params.length; i += 2) {
            request.param(params[i], params[i + 1]);
        }
        return send(request, bearer);
    }

    MvcResult patchClient(String bearer, Object id, String body) throws Exception {
        return send(patch(URL + "/" + id).contentType(MediaType.APPLICATION_JSON).content(body), bearer);
    }

    JsonNode ok(MvcResult result, String schema) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms(schema, content);
    }

    JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String field) throws Exception {
        List<String> names = new ArrayList<>();
        error(result, 400, "VALIDATION_ERROR").path("details").path("fields").forEach(entry -> names.add(entry.path("field").asText()));
        assertThat(names).contains(field);
    }

    List<String> names(MvcResult result) throws Exception {
        List<String> names = new ArrayList<>();
        ok(result, "ClientPage").path("items").forEach(item -> names.add(item.path("name").asText()));
        return names;
    }

    static String json(Object value) {
        return JSON.valueToTree(value).toString();
    }

    // ───────────── Validation ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"0551112233", "+99455111223", "+9945511122334", "+994 551112233", "+99455111223a", "", " +994551112233", "5"})
    void patchWithAPhoneThatIsNotPlus994AndNineDigitsIsRejected(String phone) throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(token, id, "{\"phoneNumber\":" + json(phone) + "}"), "phoneNumber");
    }

    @Test
    void patchWithANumericPhoneIsRejected() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(token, id, "{\"phoneNumber\":994551112233}"), "phoneNumber");
    }

    @ParameterizedTest
    @ValueSource(strings = {"size=101", "size=0", "size=-1", "size=abc", "page=-1", "page=abc"})
    void listWithPageOrSizeOutOfRangeIsRejected(String param) throws Exception {
        String[] pair = param.split("=");

        assertInvalid(list(token, pair[0], pair[1]), pair[0]);
    }

    @Test
    void clientAppointmentsWithPageOrSizeOutOfRangeIsRejected() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(send(get(URL + "/" + id + "/appointments").param("size", "101"), token), "size");
        assertInvalid(send(get(URL + "/" + id + "/appointments").param("page", "-1"), token), "page");
    }

    @Test
    void searchQueryOfZeroOrMoreThanSixtyCharactersIsRejected() throws Exception {
        assertInvalid(list(token, "query", ""), "query");
        assertInvalid(list(token, "query", "a".repeat(61)), "query");
        assertThat(list(token, "query", "a".repeat(60)).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void patchWithNotesOfMoreThanThousandCharactersIsRejectedAndThousandIsAccepted() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(token, id, "{\"notes\":" + json("n".repeat(1001)) + "}"), "notes");
        assertThat(ok(patchClient(token, id, "{\"notes\":" + json("n".repeat(1000)) + "}"), "Client").path("notes").asText())
                .hasSize(1000);
    }

    @ParameterizedTest
    @ValueSource(strings = {"\"A\"", "\" A \"", "\"\"", "\"   \"", "\"Leyla7\"", "\"Leyla@\"", "null", "[\"Leyla\"]", "{\"a\":1}"})
    void patchWithAnInvalidNameIsRejected(String name) throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(token, id, "{\"name\":" + name + "}"), "name");
    }

    @Test
    void patchWithANameOfMoreThanSixtyCharactersIsRejected() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(token, id, "{\"name\":" + json("a".repeat(61)) + "}"), "name");
        assertThat(ok(patchClient(token, id, "{\"name\":" + json("a".repeat(60)) + "}"), "Client").path("name").asText()).hasSize(60);
    }

    @Test
    void patchWithWrongTypesForNotesOrAnEmptyOrBrokenBodyIsAValidationErrorNotAServerError() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        assertInvalid(patchClient(token, id, "{\"notes\":[\"x\"]}"), "notes");
        assertInvalid(patchClient(token, id, "{\"notes\":{\"x\":1}}"), "notes");
        assertInvalid(patchClient(token, id, "{\"phoneNumber\":[\"+994551112233\"]}"), "phoneNumber");
        for (String bad : List.of("{}", "", "{", "[]", "null", "42", "\"x\"")) {
            error(patchClient(token, id, bad), 400, "VALIDATION_ERROR");
        }
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("Leyla");
    }

    @Test
    void aClientIdThatIsNotAUuidIsAValidationError() throws Exception {
        error(send(get(URL + "/not-a-uuid"), token), 400, "VALIDATION_ERROR");
    }

    // ───────────── PATCH ─────────────

    @Test
    void patchChangesOnlyTheSentPropertiesAndNormalizesTheName() throws Exception {
        UUID id = client(business, "Leyla", "+994551112233", Instant.now());
        jdbc.update("UPDATE clients SET notes = 'Allergic' WHERE id = ?", id);

        JsonNode renamed = ok(patchClient(token, id, "{\"name\":\"  Leyla    Məmmədova \"}"), "Client");
        assertThat(renamed.path("name").asText()).isEqualTo("Leyla Məmmədova");
        assertThat(renamed.path("phoneNumber").asText()).isEqualTo("+994551112233");
        assertThat(renamed.path("notes").asText()).isEqualTo("Allergic");

        JsonNode noted = ok(patchClient(token, id, "{\"notes\":\"Prefers mornings\"}"), "Client");
        assertThat(noted.path("name").asText()).isEqualTo("Leyla Məmmədova");
        assertThat(noted.path("notes").asText()).isEqualTo("Prefers mornings");
    }

    @Test
    void patchWithNullClearsPhoneAndNotes() throws Exception {
        UUID id = client(business, "Leyla", "+994551112233", Instant.now());
        jdbc.update("UPDATE clients SET notes = 'Allergic' WHERE id = ?", id);

        JsonNode cleared = ok(patchClient(token, id, "{\"phoneNumber\":null,\"notes\":null}"), "Client");

        assertThat(cleared.path("phoneNumber").isNull()).isTrue();
        assertThat(cleared.path("notes").isNull()).isTrue();
        assertThat(jdbc.queryForObject("SELECT phone_number FROM clients WHERE id = ?", String.class, id)).isNull();
    }

    @Test
    void patchWithANewPhoneAndWithTheClientsOwnPhoneSucceeds() throws Exception {
        UUID id = client(business, "Leyla", "+994551112233", Instant.now());

        assertThat(ok(patchClient(token, id, "{\"phoneNumber\":\"+994551112233\"}"), "Client").path("phoneNumber").asText())
                .isEqualTo("+994551112233");
        assertThat(ok(patchClient(token, id, "{\"phoneNumber\":\"+994709998877\"}"), "Client").path("phoneNumber").asText())
                .isEqualTo("+994709998877");
    }

    @Test
    void patchWithAPhoneOfAnotherClientIsAConflictWithTheOtherClientIdAndChangesNothing() throws Exception {
        UUID id = client(business, "Leyla", "+994551112233", Instant.now());
        UUID other = client(business, "Aysel", "+994709998877", Instant.now());

        JsonNode error = error(patchClient(token, id, "{\"name\":\"Renamed\",\"phoneNumber\":\"+994709998877\"}"), 409,
                "CLIENT_PHONE_EXISTS");

        assertThat(error.path("details").path("clientId").asText()).isEqualTo(other.toString());
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, id)).isEqualTo("Leyla");
        assertThat(jdbc.queryForObject("SELECT phone_number FROM clients WHERE id = ?", String.class, id)).isEqualTo("+994551112233");
    }

    @Test
    void theSamePhoneOfAnotherMastersClientIsNotAConflict() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());
        client(createBusiness(createUser()), "Aysel", "+994709998877", Instant.now());

        assertThat(ok(patchClient(token, id, "{\"phoneNumber\":\"+994709998877\"}"), "Client").path("phoneNumber").asText())
                .isEqualTo("+994709998877");
    }

    // ───────────── Core logic: list, search, derived fields ─────────────

    @Test
    void listIsSortedByLastActivityDescThenNameAscAndPaged() throws Exception {
        Instant recent = ago(Duration.ofDays(1));
        client(business, "Zaur", null, ago(Duration.ofDays(5)));
        client(business, "Bakir", null, recent);
        client(business, "Aydin", null, recent);

        assertThat(names(list(token))).containsExactly("Aydin", "Bakir", "Zaur");
        assertThat(names(list(token, "size", "2"))).containsExactly("Aydin", "Bakir");
        assertThat(names(list(token, "size", "2", "page", "1"))).containsExactly("Zaur");
        JsonNode page = ok(list(token, "size", "2", "page", "1"), "ClientPage");
        assertThat(page.path("page").asInt()).isEqualTo(1);
        assertThat(page.path("size").asInt()).isEqualTo(2);
        assertThat(page.path("totalItems").asInt()).isEqualTo(3);
        assertThat(ok(list(token), "ClientPage").path("size").asInt()).isEqualTo(20);
    }

    @Test
    void searchByNameIsCaseInsensitiveSubstring() throws Exception {
        client(business, "Leyla Məmmədova", "+994551112233", Instant.now());
        client(business, "Aysel Quliyeva", "+994709998877", Instant.now());

        assertThat(names(list(token, "query", "ley"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "LEY"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "yeva"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list(token, "query", "nobody"))).isEmpty();
    }

    /** Pins how the CI database folds case for Azerbaijani letters (TECH-07 covers the rest). */
    @Test
    void searchFoldsCaseOfAzerbaijaniLettersLikeTheCiDatabase() throws Exception {
        client(business, "LEYLA MƏMMƏDOVA", null, Instant.now());
        client(business, "ŞƏHLA", null, Instant.now());
        client(business, "İlqar", null, Instant.now());
        client(business, "ILQAR", null, Instant.now());

        assertThat(names(list(token, "query", "məm"))).containsExactly("LEYLA MƏMMƏDOVA");
        assertThat(names(list(token, "query", "şəh"))).containsExactly("ŞƏHLA");
        assertThat(names(list(token, "query", "ilqar"))).containsExactlyInAnyOrder("İlqar", "ILQAR");
    }

    @Test
    @Disabled("TECH-07: lower() maps I to i, so the dotless «ı» does not match «I»")
    void dotlessILowerCaseFindsUpperCaseI() throws Exception {
        client(business, "ILQAR", null, Instant.now());

        assertThat(names(list(token, "query", "ılqar"))).containsExactly("ILQAR");
    }

    @Test
    void phoneSearchDropsOneLeadingZeroOfTheNationalFormat() throws Exception {
        client(business, "Leyla Məmmədova", "+994551112233", Instant.now());
        client(business, "Aysel Quliyeva", "+994709998877", Instant.now());

        assertThat(names(list(token, "query", "055 111 22 33"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "0551"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "070 999"))).containsExactly("Aysel Quliyeva");
        assertThat(names(list(token, "query", "055"))).isEmpty(); // 2 digits left after the 0
        assertThat(names(list(token, "query", "0 55"))).isEmpty();
    }

    @Test
    void searchByPhoneDigitsNeedsAtLeastThreeDigitsAndIgnoresOtherCharacters() throws Exception {
        client(business, "Leyla Məmmədova", "+994551112233", Instant.now());
        client(business, "Aysel Quliyeva", "+994709998877", Instant.now());

        assertThat(names(list(token, "query", "111 22"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "+994 (55) 111"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "551"))).containsExactly("Leyla Məmmədova");
        assertThat(names(list(token, "query", "55"))).isEmpty();
        assertThat(names(list(token, "query", "5 5"))).isEmpty();
    }

    @Test
    void percentUnderscoreAndBackslashInTheQueryAreLiteral() throws Exception {
        client(business, "Ab%cd", null, Instant.now());
        client(business, "Abxcd", null, Instant.now());
        client(business, "Ef_gh", null, Instant.now());
        client(business, "Efxgh", null, Instant.now());
        client(business, "Ij\\kl", null, Instant.now());

        assertThat(names(list(token, "query", "%"))).containsExactly("Ab%cd");
        assertThat(names(list(token, "query", "b%c"))).containsExactly("Ab%cd");
        assertThat(names(list(token, "query", "_"))).containsExactly("Ef_gh");
        assertThat(names(list(token, "query", "f_g"))).containsExactly("Ef_gh");
        assertThat(names(list(token, "query", "\\"))).containsExactly("Ij\\kl");
        assertThat(names(list(token, "query", "'; DROP TABLE clients; --"))).isEmpty();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM clients WHERE business_id = ?", Integer.class, business)).isEqualTo(5);
    }

    @Test
    void derivedFieldsCountOnlyCompletedAndTheNextFutureScheduledAppointment() throws Exception {
        UUID id = client(business, "Leyla", "+994551112233", Instant.now());
        Instant lastVisit = ago(Duration.ofDays(3));
        Instant next = ago(Duration.ofDays(-2));
        appointment(business, id, "completed", ago(Duration.ofDays(10)), "30.00");
        appointment(business, id, "completed", lastVisit, "45");
        appointment(business, id, "cancelled", ago(Duration.ofDays(2)), "99.00");
        appointment(business, id, "no_show", ago(Duration.ofDays(1)), "20.00");
        appointment(business, id, "scheduled", ago(Duration.ofDays(1)), "15.00"); // in the past: not «next»
        appointment(business, id, "scheduled", next, "50.00");
        appointment(business, id, "scheduled", ago(Duration.ofDays(-5)), "50.00");

        JsonNode client = ok(send(get(URL + "/" + id), token), "Client");

        assertThat(client.path("visitsCount").asInt()).isEqualTo(2);
        assertThat(client.path("totalSpentAmount").asText()).isEqualTo("75.00");
        assertThat(client.path("currency").asText()).isEqualTo("AZN");
        assertThat(Instant.parse(client.path("lastVisitAt").asText())).isEqualTo(lastVisit);
        assertThat(Instant.parse(client.path("nextAppointmentAt").asText())).isEqualTo(next);
        JsonNode listed = ok(list(token), "ClientPage").path("items").get(0);
        assertThat(listed.path("visitsCount").asInt()).isEqualTo(2);
        assertThat(listed.path("totalSpentAmount").asText()).isEqualTo("75.00");
        assertThat(Instant.parse(listed.path("nextAppointmentAt").asText())).isEqualTo(next);
    }

    /** Defence in depth: V1 has no composite FK, so an appointment may carry another business id (Leyla F-3). */
    @Test
    void anAppointmentOfAnotherBusinessLinkedToMyClientIsNeitherCountedNorListed() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());
        UUID mine = appointment(business, id, "completed", ago(Duration.ofDays(2)), "10.00");
        appointment(createBusiness(createUser()), id, "completed", ago(Duration.ofDays(1)), "99.00");

        JsonNode client = ok(send(get(URL + "/" + id), token), "Client");
        assertThat(client.path("visitsCount").asInt()).isEqualTo(1);
        assertThat(client.path("totalSpentAmount").asText()).isEqualTo("10.00");
        JsonNode page = ok(send(get(URL + "/" + id + "/appointments"), token), "AppointmentPage");
        assertThat(page.path("totalItems").asInt()).isEqualTo(1);
        assertThat(page.path("items").get(0).path("id").asText()).isEqualTo(mine.toString());
    }

    @Test
    void aClientWithoutAppointmentsHasZeroTotalsAndNullDates() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        JsonNode client = ok(send(get(URL + "/" + id), token), "Client");

        assertThat(client.path("visitsCount").asInt()).isZero();
        assertThat(client.path("totalSpentAmount").asText()).isEqualTo("0.00");
        assertThat(client.path("lastVisitAt").isNull()).isTrue();
        assertThat(client.path("nextAppointmentAt").isNull()).isTrue();
        assertThat(client.path("phoneNumber").isNull()).isTrue();
        assertThat(client.path("notes").isNull()).isTrue();
    }

    @Test
    void clientAppointmentsAreSortedByStartDescendingAndPaged() throws Exception {
        UUID id = client(business, "Leyla", "+994551112233", Instant.now());
        UUID other = client(business, "Aysel", null, Instant.now());
        UUID oldest = appointment(business, id, "completed", ago(Duration.ofDays(10)), "30");
        UUID middle = appointment(business, id, "cancelled", ago(Duration.ofDays(3)), "45");
        UUID newest = appointment(business, id, "scheduled", ago(Duration.ofDays(-2)), "50.5");
        appointment(business, other, "completed", ago(Duration.ofDays(1)), "10");

        JsonNode page = ok(send(get(URL + "/" + id + "/appointments"), token), "AppointmentPage");

        List<String> ids = new ArrayList<>();
        page.path("items").forEach(item -> ids.add(item.path("id").asText()));
        assertThat(ids).containsExactly(newest.toString(), middle.toString(), oldest.toString());
        assertThat(page.path("totalItems").asInt()).isEqualTo(3);
        JsonNode first = page.path("items").get(0);
        assertThat(first.path("client").path("id").asText()).isEqualTo(id.toString());
        assertThat(first.path("client").path("name").asText()).isEqualTo("Leyla");
        assertThat(first.path("client").path("phoneNumber").asText()).isEqualTo("+994551112233");
        assertThat(first.path("priceAmount").asText()).isEqualTo("50.50");
        assertThat(first.path("currency").asText()).isEqualTo("AZN");
        assertThat(first.path("status").asText()).isEqualTo("scheduled");
        assertThat(first.path("source").asText()).isEqualTo("manual");
        assertThat(first.path("serviceId").isNull()).isTrue();
        assertThat(first.path("bookedName").isNull()).isTrue();

        JsonNode second = ok(send(get(URL + "/" + id + "/appointments").param("size", "2").param("page", "1"), token), "AppointmentPage");
        assertThat(second.path("items")).hasSize(1);
        assertThat(second.path("items").get(0).path("id").asText()).isEqualTo(oldest.toString());
        assertThat(second.path("totalItems").asInt()).isEqualTo(3);
    }

    // ───────────── Security ─────────────

    @Test
    void anotherMastersClientIsNotFoundAndNotListedAndNotChanged() throws Exception {
        UUID otherUser = createUser();
        UUID otherBusiness = createBusiness(otherUser);
        UUID foreign = client(otherBusiness, "Foreign One", "+994551112233", Instant.now());
        appointment(otherBusiness, foreign, "completed", ago(Duration.ofDays(1)), "10");
        client(business, "Mine", null, Instant.now());

        error(send(get(URL + "/" + foreign), token), 404, "NOT_FOUND");
        error(patchClient(token, foreign, "{\"name\":\"Hijacked\"}"), 404, "NOT_FOUND");
        error(send(get(URL + "/" + foreign + "/appointments"), token), 404, "NOT_FOUND");
        error(send(get(URL + "/" + UUID.randomUUID()), token), 404, "NOT_FOUND");
        assertThat(names(list(token))).containsExactly("Mine");
        assertThat(names(list(token, "query", "Foreign"))).isEmpty();
        assertThat(names(list(token, "query", "111 22"))).isEmpty();
        assertThat(jdbc.queryForObject("SELECT name FROM clients WHERE id = ?", String.class, foreign)).isEqualTo("Foreign One");
        // The owner still sees it.
        String otherToken = jwtService.issueAccessToken(otherUser);
        assertThat(ok(send(get(URL + "/" + foreign), otherToken), "Client").path("name").asText()).isEqualTo("Foreign One");
    }

    @Test
    void everyEndpointRequiresAuthentication() throws Exception {
        UUID id = client(business, "Leyla", null, Instant.now());

        for (MockHttpServletRequestBuilder request : List.of(get(URL), get(URL + "/" + id), get(URL + "/" + id + "/appointments"),
                patch(URL + "/" + id).contentType(MediaType.APPLICATION_JSON).content("{\"notes\":\"x\"}"))) {
            MvcResult result = mvc.perform(request).andReturn();
            error(result, 401, "UNAUTHORIZED");
        }
    }

    @Test
    void fifteenHundredClientsAreListedAndSearchedWithoutAnyLimit() throws Exception {
        Instant base = ago(Duration.ofDays(1));
        List<Object[]> rows = new ArrayList<>();
        for (int i = 1; i <= 1500; i++) {
            rows.add(new Object[] {UUID.randomUUID(), business, String.format("Client %04d", i), String.format("+994550%06d", i),
                    Timestamp.from(base.minusSeconds(i))});
        }
        jdbc.batchUpdate("INSERT INTO clients (id, business_id, name, phone_number, last_activity_at) VALUES (?, ?, ?, ?, ?)", rows);

        JsonNode first = ok(list(token, "size", "100"), "ClientPage");
        assertThat(first.path("items")).hasSize(100);
        assertThat(first.path("totalItems").asInt()).isEqualTo(1500);
        assertThat(first.path("items").get(0).path("name").asText()).isEqualTo("Client 0001");
        JsonNode last = ok(list(token, "size", "100", "page", "14"), "ClientPage");
        assertThat(last.path("items")).hasSize(100);
        assertThat(last.path("items").get(99).path("name").asText()).isEqualTo("Client 1500");
        assertThat(ok(list(token, "size", "100", "page", "15"), "ClientPage").path("items")).isEmpty();
        assertThat(ok(list(token), "ClientPage").path("items")).hasSize(20);

        JsonNode byName = ok(list(token, "query", "client", "size", "100"), "ClientPage");
        assertThat(byName.path("totalItems").asInt()).isEqualTo(1500);
        assertThat(names(list(token, "query", "Client 1500"))).containsExactly("Client 1500");
        assertThat(names(list(token, "query", "550001499"))).containsExactly("Client 1499");
    }
}
