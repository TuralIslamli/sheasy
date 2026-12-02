package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * Master A (the caller of the helpers) and master B with a business and a token each; direct inserts of clients,
 * services and appointments. The application clock runs in real time (it is not frozen), so slots are computed from now.
 */
abstract class AppointmentsTestBase extends IntegrationTest {

    static final ObjectMapper JSON = new ObjectMapper();
    static final String URL = "/v1/appointments";

    @Autowired
    JwtService jwtService;

    UUID business;
    String token;
    UUID otherBusiness;
    String otherToken;

    @BeforeEach
    void masters() {
        UUID user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
        UUID other = createUser();
        otherBusiness = createBusiness(other);
        otherToken = jwtService.issueAccessToken(other);
    }

    // ───────────── time ─────────────

    /** A 5-minute boundary at {@code now + offset}, whole seconds. */
    static Instant slot(Duration offset) {
        long seconds = Instant.now().plus(offset).getEpochSecond();
        return Instant.ofEpochSecond(seconds - seconds % 300);
    }

    // ───────────── requests ─────────────

    MvcResult send(MockHttpServletRequestBuilder request, String bearer) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    MvcResult create(String body) throws Exception {
        return send(post(URL).contentType(MediaType.APPLICATION_JSON).content(body), token);
    }

    MvcResult create(String bearer, String body) throws Exception {
        return send(post(URL).contentType(MediaType.APPLICATION_JSON).content(body), bearer);
    }

    MvcResult edit(Object id, String body) throws Exception {
        return send(patch(URL + "/" + id).contentType(MediaType.APPLICATION_JSON).content(body), token);
    }

    MvcResult status(Object id, String status) throws Exception {
        return status(token, id, status);
    }

    MvcResult status(String bearer, Object id, String status) throws Exception {
        return send(post(URL + "/" + id + "/status").contentType(MediaType.APPLICATION_JSON)
                .content("{\"status\":" + json(status) + "}"), bearer);
    }

    MvcResult statusRaw(Object id, String body) throws Exception {
        return send(post(URL + "/" + id + "/status").contentType(MediaType.APPLICATION_JSON).content(body), token);
    }

    MvcResult fetch(Object id) throws Exception {
        return send(get(URL + "/" + id), token);
    }

    MvcResult list(String from, String to, String... more) throws Exception {
        return listAs(token, from, to, more);
    }

    MvcResult listAs(String bearer, String from, String to, String... more) throws Exception {
        MockHttpServletRequestBuilder request = get(URL).param("from", from).param("to", to);
        for (int i = 0; i < more.length; i += 2) {
            request.param(more[i], more[i + 1]);
        }
        return send(request, bearer);
    }

    /** Body with a new client and a custom service of 60 minutes at {@code startsAt}. */
    static String body(Instant startsAt) {
        return "{\"client\":{\"name\":\"Aysel Məmmədova\",\"phoneNumber\":\"+994501112233\"},\"serviceName\":\"Manikür\","
                + "\"durationMinutes\":60,\"startsAt\":\"" + startsAt + "\"}";
    }

    /** {@code body} (a JSON object) with one more property, e.g. {@code "allowOverlap":true}. */
    static String with(String body, String property) {
        return body.substring(0, body.length() - 1) + "," + property + "}";
    }

    static String json(Object value) {
        return JSON.valueToTree(value).toString();
    }

    // ───────────── responses ─────────────

    /** Status 200 or 201 and a body that conforms to {@code Appointment}. */
    JsonNode appointment(MvcResult result, int status) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        return SpecSchemaContract.assertConforms("Appointment", content);
    }

    /** Also checks that the body is an {@code ErrorResponse} without internals. */
    JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        assertThat(content).doesNotContain("Exception", "app.sheasy", "jackson", "\tat ", "SQL", "appointments_");
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String field) throws Exception {
        List<String> fields = new ArrayList<>();
        error(result, 400, "VALIDATION_ERROR").path("details").path("fields").forEach(f -> fields.add(f.path("field").asText()));
        assertThat(fields).contains(field);
    }

    /** The ids of a list response in order; the body is exactly {@code {items: [Appointment]}}. */
    List<String> ids(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        JsonNode json = JSON.readTree(content);
        assertThat(json.fieldNames()).toIterable().containsExactly("items");
        List<String> ids = new ArrayList<>();
        for (JsonNode item : json.path("items")) {
            SpecSchemaContract.assertConforms("Appointment", item.toString());
            ids.add(item.path("id").asText());
        }
        return ids;
    }

    // ───────────── direct inserts ─────────────

    UUID client(UUID owner, String name, String phone) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, ?, ?)", id, owner, name, phone);
        return id;
    }

    /** {@code active = false} or {@code deleted = true} service of 60 minutes. */
    UUID service(UUID owner, String name, int minutes, String price, boolean active, boolean deleted) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, deleted_at) "
                + "VALUES (?, ?, ?, ?, ?::numeric, ?, CASE WHEN ? THEN now() END)", id, owner, name, minutes, price, active, deleted);
        return id;
    }

    UUID service(UUID owner, String name, int minutes, String price) {
        return service(owner, name, minutes, price, true, false);
    }

    UUID row(UUID owner, UUID client, String status, Instant startsAt, int minutes) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, "
                        + "starts_at, ends_at, status, source) VALUES (?, ?, ?, 'Manikür', ?, 20, ?, ?, ?, 'manual')", id, owner, client,
                minutes, Timestamp.from(startsAt), Timestamp.from(startsAt.plus(Duration.ofMinutes(minutes))), status);
        return id;
    }

    int count(String sql, Object... args) {
        return jdbc.queryForObject(sql, Integer.class, args);
    }
}
