package app.sheasy.error;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import com.fasterxml.jackson.databind.JsonNode;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

@ExtendWith(OutputCaptureExtension.class)
class ErrorHandlingTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Test
    void schemaViolationsNameJsonFields() throws Exception {
        String body = """
                {"name": " ", "code": "x", "phoneNumber": "0501234567", "count": 11}
                """;
        JsonNode json = postValidation(body, 400);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(fields(json)).containsEntry("name", "required").containsEntry("code", "too_short")
                .containsEntry("phoneNumber", "pattern").containsEntry("count", "max");
    }

    @Test
    void sizeAboveMaxIsTooLongAndBelowMinIsMin() throws Exception {
        JsonNode json = postValidation("""
                {"name": "ok", "code": "abcdefgh", "count": 0}
                """, 400);
        assertThat(fields(json)).containsEntry("code", "too_long").containsEntry("count", "min");
    }

    /** Body fields keep their names when a path parameter is constrained too (method validation, not @Valid alone). */
    @Test
    void bodyFieldsNextToConstrainedParameterKeepTheirNames() throws Exception {
        MvcResult result = mvc.perform(post("/v1/test/validation/BAD").header(HttpHeaders.AUTHORIZATION, bearer())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"code\": \"a\", \"phoneNumber\": \"050\"}"))
                .andExpect(status().isBadRequest()).andReturn();
        JsonNode json = ErrorResponseContract.assertConforms(result.getResponse().getContentAsString());
        assertThat(fields(json)).containsOnly(Map.entry("id", "pattern"), Map.entry("name", "required"),
                Map.entry("code", "too_short"), Map.entry("phoneNumber", "pattern"));
    }

    @Test
    void unknownEnumValueIsEnum() throws Exception {
        JsonNode json = postValidation("""
                {"name": "ok", "locale": "de"}
                """, 400);
        assertThat(fields(json)).containsEntry("locale", "enum");
    }

    @Test
    void wrongTypeIsFormat() throws Exception {
        JsonNode json = postValidation("""
                {"name": "ok", "count": "many"}
                """, 400);
        assertThat(fields(json)).containsEntry("count", "format");
    }

    @Test
    void malformedJsonIsValidationError() throws Exception {
        JsonNode json = postValidation("{\"name\": \"Secret123", 400);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(json.toString()).doesNotContain("Secret123");
    }

    @Test
    void validBodyPasses() throws Exception {
        mvc.perform(post("/v1/test/validation").header(HttpHeaders.AUTHORIZATION, bearer())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"name\": \"ok\", \"locale\": \"az\"}"))
                .andExpect(status().isNoContent());
    }

    @Test
    void unknownRouteIsNotFound() throws Exception {
        MvcResult authenticated = mvc.perform(get("/v1/does-not-exist").header(HttpHeaders.AUTHORIZATION, bearer()))
                .andExpect(status().isNotFound()).andReturn();
        assertThat(ErrorResponseContract.assertConforms(authenticated.getResponse().getContentAsString())
                .path("code").asText()).isEqualTo("NOT_FOUND");

        MvcResult publicRoute = mvc.perform(get("/v1/public/does-not-exist")).andExpect(status().isNotFound()).andReturn();
        ErrorResponseContract.assertConforms(publicRoute.getResponse().getContentAsString());
    }

    @Test
    void unsupportedMethodIsNotFound() throws Exception {
        MvcResult result = mvc.perform(delete("/v1/test/secure").header(HttpHeaders.AUTHORIZATION, bearer()))
                .andExpect(status().isNotFound()).andReturn();
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("NOT_FOUND");
    }

    @Test
    void unsupportedContentTypeIsValidationError() throws Exception {
        MvcResult result = mvc.perform(post("/v1/test/validation").header(HttpHeaders.AUTHORIZATION, bearer())
                        .contentType(MediaType.TEXT_PLAIN).content("name=ok"))
                .andExpect(status().isBadRequest()).andReturn();
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("VALIDATION_ERROR");
    }

    @Test
    void notAcceptableIsValidationErrorWithJsonBodyDespiteAcceptHeader() throws Exception {
        MvcResult result = mvc.perform(get("/v1/test/secure").header(HttpHeaders.AUTHORIZATION, bearer())
                        .accept(MediaType.TEXT_HTML))
                .andExpect(status().isBadRequest()).andReturn();
        assertThat(result.getResponse().getContentType()).startsWith(MediaType.APPLICATION_JSON_VALUE);
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("VALIDATION_ERROR");
    }

    @Test
    void unhandledExceptionIsInternalErrorWithoutDetails(CapturedOutput output) throws Exception {
        MvcResult result = mvc.perform(get("/v1/test/boom").header(HttpHeaders.AUTHORIZATION, bearer()))
                .andExpect(status().isInternalServerError()).andReturn();
        String body = result.getResponse().getContentAsString();
        JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo("INTERNAL_ERROR");
        assertThat(json.has("details")).isFalse();
        assertThat(body).doesNotContain("IllegalStateException").doesNotContain("secret detail").doesNotContain("at app.");
        // Logged for diagnosis, but without the exception message (may contain PII).
        assertThat(output.getOut()).contains("java.lang.IllegalStateException").contains(json.path("traceId").asText())
                .doesNotContain("secret detail").doesNotContain("Aysel");
    }

    @Test
    void timestampsAreSerializedInUtc() throws Exception {
        String body = mvc.perform(get("/v1/test/time").header(HttpHeaders.AUTHORIZATION, bearer()))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        assertThat(body).contains("\"instant\":\"2026-12-01T06:30:00Z\"").contains("\"offset\":\"2026-12-01T06:30:00Z\"");
    }

    /** Support-port-only codes are not in the public contract (specs/support-tools.md §2.4 rule 9, §6). */
    private static final Set<String> SUPPORT_PORT_ONLY = Set.of("PHONE_MISMATCH", "NO_CONTACT_PHONE");

    @Test
    void errorCodesMatchSpecList() {
        assertThat(Arrays.stream(ErrorCode.values()).map(Enum::name).filter(code -> !SUPPORT_PORT_ONLY.contains(code))
                .collect(Collectors.toSet()))
                .isEqualTo(ErrorResponseContract.specCodes());
    }

    private JsonNode postValidation(String body, int expectedStatus) throws Exception {
        MvcResult result = mvc.perform(post("/v1/test/validation").header(HttpHeaders.AUTHORIZATION, bearer())
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().is(expectedStatus)).andReturn();
        return ErrorResponseContract.assertConforms(result.getResponse().getContentAsString());
    }

    private static Map<String, String> fields(JsonNode json) {
        Map<String, String> fields = new HashMap<>();
        json.path("details").path("fields").forEach(f -> fields.put(f.path("field").asText(), f.path("code").asText()));
        return fields;
    }

    private String bearer() {
        return "Bearer " + jwtService.issueAccessToken(createUser());
    }
}
