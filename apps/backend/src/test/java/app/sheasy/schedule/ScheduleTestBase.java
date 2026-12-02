package app.sheasy.schedule;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.config.TimeConfig;
import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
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
 * Master A (the default caller) and master B with a business and a token each; direct inserts of days off, clients and
 * appointments. The application clock runs in real time; tests that need fixed dates move it with {@code clock.startAt}.
 */
abstract class ScheduleTestBase extends IntegrationTest {

    static final ObjectMapper JSON = new ObjectMapper();
    static final String DAYS_OFF = "/v1/me/days-off";
    static final String CONFLICTS = "/v1/me/schedule-conflicts";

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

    /** Today in Asia/Baku by the application clock. */
    LocalDate today() {
        return LocalDate.ofInstant(clock.instant(), TimeConfig.BUSINESS_ZONE);
    }

    static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }

    // ───────────── requests ─────────────

    MvcResult send(MockHttpServletRequestBuilder request, String bearer) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    MvcResult create(String body) throws Exception {
        return create(token, body);
    }

    MvcResult create(String bearer, String body) throws Exception {
        return send(post(DAYS_OFF).contentType(MediaType.APPLICATION_JSON).content(body), bearer);
    }

    MvcResult create(LocalDate start, LocalDate end) throws Exception {
        return create(range(start, end));
    }

    MvcResult edit(String bearer, Object id, String body) throws Exception {
        return send(patch(DAYS_OFF + "/" + id).contentType(MediaType.APPLICATION_JSON).content(body), bearer);
    }

    MvcResult edit(Object id, String body) throws Exception {
        return edit(token, id, body);
    }

    MvcResult remove(String bearer, Object id) throws Exception {
        return send(delete(DAYS_OFF + "/" + id), bearer);
    }

    MvcResult listDaysOff(String bearer) throws Exception {
        return send(get(DAYS_OFF), bearer);
    }

    MvcResult conflicts(String bearer, String... params) throws Exception {
        MockHttpServletRequestBuilder request = get(CONFLICTS);
        for (int i = 0; i < params.length; i += 2) {
            request.param(params[i], params[i + 1]);
        }
        return send(request, bearer);
    }

    /** Saves the week with {@code PUT /v1/me/working-hours} (PROFILE-03), e.g. {@code WorkingHoursApiTest.week(...)}. */
    void workingHours(String bearer, String week) throws Exception {
        MvcResult result = send(put("/v1/me/working-hours").contentType(MediaType.APPLICATION_JSON).content(week), bearer);
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(200);
    }

    static String range(LocalDate start, LocalDate end) {
        return "{\"startDate\":\"" + start + "\",\"endDate\":\"" + end + "\"}";
    }

    static String range(LocalDate start, LocalDate end, String label) {
        return "{\"startDate\":\"" + start + "\",\"endDate\":\"" + end + "\",\"label\":" + json(label) + "}";
    }

    static String json(Object value) {
        return JSON.valueToTree(value).toString();
    }

    // ───────────── responses ─────────────

    /** Status {@code status} and a body that conforms to {@code DayOff}. */
    JsonNode dayOff(MvcResult result, int status) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        return SpecSchemaContract.assertConforms("DayOff", content);
    }

    /** The ids of {@code GET /v1/me/days-off} in order; the body is exactly {@code {items: [DayOff]}}. */
    List<String> dayOffIds(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        JsonNode json = JSON.readTree(content);
        assertThat(json.fieldNames()).toIterable().containsExactly("items");
        List<String> ids = new ArrayList<>();
        for (JsonNode item : json.path("items")) {
            SpecSchemaContract.assertConforms("DayOff", item.toString());
            ids.add(item.path("id").asText());
        }
        return ids;
    }

    /** Also checks that the body is an {@code ErrorResponse} without internals. */
    JsonNode error(MvcResult result, int status, String code) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(status);
        assertThat(content).doesNotContain("Exception", "app.sheasy", "jackson", "\tat ", "SQL", "days_off");
        JsonNode json = ErrorResponseContract.assertConforms(content);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String field, String code) throws Exception {
        List<String> fields = new ArrayList<>();
        error(result, 400, "VALIDATION_ERROR").path("details").path("fields")
                .forEach(f -> fields.add(f.path("field").asText() + ":" + f.path("code").asText()));
        assertThat(fields).contains(field + ":" + code);
    }

    void assertReason(MvcResult result, String reason) throws Exception {
        assertThat(error(result, 400, "DAY_OFF_INVALID").path("details").path("reason").asText()).isEqualTo(reason);
    }

    // ───────────── direct inserts ─────────────

    UUID dayOffRow(UUID owner, LocalDate start, LocalDate end) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (?, ?, ?, ?)", id, owner, start, end);
        return id;
    }

    UUID client(UUID owner, String name, String phone) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, ?, ?)", id, owner, name, phone);
        return id;
    }

    UUID appointment(UUID owner, UUID client, String status, Instant startsAt, int minutes) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, "
                        + "starts_at, ends_at, status, source) VALUES (?, ?, ?, 'Manikür', ?, 20, ?, ?, ?, 'manual')", id, owner,
                client, minutes, Timestamp.from(startsAt), Timestamp.from(startsAt.plus(Duration.ofMinutes(minutes))), status);
        return id;
    }

    int count(String sql, Object... args) {
        return jdbc.queryForObject(sql, Integer.class, args);
    }
}
