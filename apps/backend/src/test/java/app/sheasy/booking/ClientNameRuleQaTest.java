package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertTimeout;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.fasterxml.jackson.databind.JsonNode;
import java.text.Normalizer;
import java.time.Duration;
import java.util.UUID;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.function.ThrowingSupplier;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.MethodSource;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** Idrak (QA) AUD-02, PR #200: one name through all three endpoints (inline client, PATCH client, public booking). */
class ClientNameRuleQaTest extends BookingTestBase {

    private static final String OK = "ok";

    /** Name as the inside of a JSON string literal, expected code in the master's app, expected code on the public page. */
    static Stream<Arguments> names() {
        return Stream.of(
                // passed before 0e28eed
                same("\\u200D\\u200D", "format"), same("\\uFE0F\\uFE0F", "format"), same("\\u2800\\u2800", "format"),
                same("Ay\\uD83Csel", "format"), same("A\\u200D", "format"), same("A\\u034F", "too_short"),
                // Tural 22.12: free names
                same("Aysel 2", OK), same("Leyla (salon)", OK), same("Nərmin 🌸", OK), same("👩\\u200D👧 Aysel", OK),
                same("👍🏽 Aysel", OK), same("👩🏽\\u200D💻 Aysel", OK), same("O'Neil", OK), same("Əli", OK),
                same("Şükürova-Əliyeva", OK), same("🌸🌸", OK), same("07", OK),
                same("S\\u0327u\\u0308ku\\u0308rova G\\u0306 I\\u0307lkin", OK),
                same("ə".repeat(60), OK), same("ə".repeat(61), "too_long"), same("🌸".repeat(60), OK), same("🌸".repeat(61), "too_long"),
                // TECH-61: 60 code points in their longest raw form
                same(Normalizer.normalize("\u1F82".repeat(60), Normalizer.Form.NFD), OK), same("👩🏽\u200D💻".repeat(15), OK),
                // TECH-64: ZWJ before an arrow, the flag of England (tags), blank symbols
                same("Ana 🙂\u200D↔\uFE0F", OK), same("Ana 🙂\u200D↕\uFE0F", OK), same("Ana\\u200DBob", "format"),
                same("Ana 🏴\uDB40\uDC67\uDB40\uDC62\uDB40\uDC65\uDB40\uDC6E\uDB40\uDC67\uDB40\uDC7F", OK), same("Ana\uDB40\uDC67\uDB40\uDC62", "format"),
                same("Ana 🏴\uDB40\uDC75\uDB40\uDC73\uDB40\uDC63\uDB40\uDC61\uDB40\uDC7F", "format"), // tags of "usca"
                same("\uD80D\uDC41\uD80D\uDC41", "format"), same("\uD80D\uDC42\uD80D\uDC42", "format"),
                same("\uFFFC\uFFFC", "format"), same("\u303F\u303F", "format"), same("\uD834\uDD59\uD834\uDD59", "format"),
                same("A\uFFFC", "too_short"), same("Ana\uFFFC", OK),
                // PO 22.12: links only on the public page
                Arguments.of("http://x.az", OK, "format"), Arguments.of("WWW.x.az", OK, "format"), Arguments.of("a@b.az", OK, "format"),
                Arguments.of("http：／／x.az", OK, "format"), Arguments.of("ｗｗｗ．x.az", OK, "format"), Arguments.of("a＠b.az", OK, "format"),
                // D-140: a phone number (7 or more digits, only spaces or dashes between them) only in the master's app
                same("Aysel 123456", OK), same("Aysel 12 34 56", OK), same("Leyla 15.30-16.00", OK), same("Leyla (3-cü mərtəbə) 2", OK),
                Arguments.of("Aysel 1234567", OK, "format"),
                Arguments.of("Aysel 0501234567", OK, "format"), Arguments.of("Aysel １２３４５６７", OK, "format"),
                Arguments.of("Aysel 123 4567", OK, "format"), Arguments.of("Leyla 050 123 45 67", OK, "format"),
                Arguments.of("Leyla 050-123-45-67", OK, "format"), Arguments.of("(050) 123-45-67", OK, "format"));
    }

    @ParameterizedTest
    @MethodSource("names")
    void theSameNameThroughEveryEndpoint(String name, String inApp, String onPublicPage) throws Exception {
        Master m = master();
        // D-123: names are stored and returned in NFC
        String expected = Normalizer.normalize(JSON.readTree("\"" + name + "\"").asText(), Normalizer.Form.NFC);

        check(send(m, post("/v1/appointments"), "{\"client\":{\"name\":\"" + name + "\"},\"serviceName\":\"X\",\"durationMinutes\":30,"
                + "\"startsAt\":\"" + baku("2026-12-03T10:00") + "\"}"), 201, inApp, "client.name", "/client/name", expected);

        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Leyla')", id, m.business());
        check(send(m, patch("/v1/clients/" + id), "{\"name\":\"" + name + "\"}"), 200, inApp, "name", "/name", expected);

        String booking = JSON.writeValueAsString(body(m, WEDNESDAY_10, "NAME", phone())).replace("NAME", name);
        check(book(m.slug(), booking, uniqueKey(), uniqueKey(), randomIp()), 201, onPublicPage, "clientName", "/clientName", expected);
    }

    /** TECH-61: 120 000 combining marks (240 KB, under the body limit) took NFC many seconds, on the public page without a login. */
    @Test
    void hugeRunOfCombiningMarksIsRejectedFastOnEveryPath() throws Exception {
        Master m = master();
        String name = "A" + "\u0301\u0323".repeat(60_000);
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Leyla')", id, m.business());

        check(fast(() -> book(m.slug(), body(m, WEDNESDAY_10, name, phone()), uniqueKey(), uniqueKey(), randomIp())),
                0, "too_long", "clientName", null, null);
        check(fast(() -> send(m, post("/v1/appointments"), "{\"client\":{\"name\":\"" + name + "\"},\"serviceName\":\"X\","
                + "\"durationMinutes\":30,\"startsAt\":\"" + baku("2026-12-03T10:00") + "\"}")), 0, "too_long", "client.name", null, null);
        check(fast(() -> send(m, patch("/v1/clients/" + id), "{\"name\":\"" + name + "\"}")), 0, "too_long", "name", null, null);
        check(fast(() -> send(m, patch("/v1/me/profile"), "{\"displayName\":\"" + name + "\"}")), 0, "too_long", "displayName", null, null);
        // The search checks its length (@Size) before NFC: keep it that way.
        MvcResult search = fast(() -> mvc.perform(get("/v1/clients").param("query", name)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn());
        assertThat(search.getResponse().getStatus()).isEqualTo(400);
    }

    private static MvcResult fast(ThrowingSupplier<MvcResult> request) {
        return assertTimeout(Duration.ofSeconds(3), request);
    }

    private MvcResult send(Master m, MockHttpServletRequestBuilder request, String body) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m)).contentType(MediaType.APPLICATION_JSON)
                .content(body)).andReturn();
    }

    private static void check(MvcResult result, int success, String code, String field, String pointer, String name) throws Exception {
        String content = result.getResponse().getContentAsString();
        JsonNode json = JSON.readTree(content);
        if (OK.equals(code)) {
            assertThat(result.getResponse().getStatus()).as(content).isEqualTo(success);
            assertThat(json.at(pointer).asText()).isEqualTo(name);
            return;
        }
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(400);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        JsonNode fields = json.path("details").path("fields");
        assertThat(fields).hasSize(1);
        assertThat(fields.get(0).path("field").asText()).isEqualTo(field);
        assertThat(fields.get(0).path("code").asText()).isEqualTo(code);
    }

    private static Arguments same(String name, String code) {
        return Arguments.of(name, code, code);
    }
}
