package app.sheasy.common.error;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import com.fasterxml.jackson.databind.JsonNode;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** TECH-04: a JSON request body over 256 KB is {@code 400 VALIDATION_ERROR}, with no internals in the response. */
class BodyLimitTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    static String padded(String head, int padding) {
        return head + "\"padding\":\"" + "x".repeat(padding) + "\"}";
    }

    String token() {
        UUID user = createUser();
        createBusiness(user);
        return "Bearer " + jwtService.issueAccessToken(user);
    }

    void assertRejected(int status, String body) throws Exception {
        assertThat(status).as(body).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(body).doesNotContain("Exception", "jackson", "StreamConstraints", "app.sheasy", "at java.", "\"trace\"", "xxxx");
    }

    @Test
    void profilePatchOverTheLimitIsRejected() throws Exception {
        MvcResult result = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, token())
                .contentType(MediaType.APPLICATION_JSON).content(padded("{\"displayName\":\"Ay\",", 300_000))).andReturn();
        assertRejected(result.getResponse().getStatus(), result.getResponse().getContentAsString());
    }

    @Test
    void profilePatchJustBelowTheLimitStillPasses() throws Exception {
        MvcResult result = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, token())
                .contentType(MediaType.APPLICATION_JSON).content(padded("{\"displayName\":\"Ay\",", 250_000))).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(200);
    }

    @Test
    void publicPostOver1MbIsRejected() throws Exception {
        MvcResult result = mvc.perform(post("/v1/auth/email/start").contentType(MediaType.APPLICATION_JSON)
                .content(padded("{\"email\":\"a@example.com\",", 1_100_000))).andReturn();
        assertRejected(result.getResponse().getStatus(), result.getResponse().getContentAsString());
    }

    @Test
    void truncatedBodyOverTheLimitIsRejectedNot500() throws Exception {
        // Cut off mid-string: the parser hits the length limit before the missing end.
        MvcResult result = mvc.perform(post("/v1/auth/email/start").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"a@example.com\",\"padding\":\"" + "x".repeat(300_000))).andReturn();
        assertRejected(result.getResponse().getStatus(), result.getResponse().getContentAsString());
    }

    @Test
    void truncatedBodyBelowTheLimitIsRejectedNot500() throws Exception {
        // Same cut, but under the limit: the parser hits the end of input first.
        MvcResult result = mvc.perform(post("/v1/auth/email/start").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"a@example.com\",\"padding\":\"" + "x".repeat(200_000))).andReturn();
        assertRejected(result.getResponse().getStatus(), result.getResponse().getContentAsString());
    }
}
