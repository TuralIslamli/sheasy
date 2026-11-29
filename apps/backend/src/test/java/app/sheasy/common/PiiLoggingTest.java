package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;

/** AC log-capture tests (AUTH-00 rule 7, D-48). Captures the real JSON console output. */
@ExtendWith(OutputCaptureExtension.class)
class PiiLoggingTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Test
    void clientSearchQueryIsNotLogged(CapturedOutput output) throws Exception {
        String token = jwtService.issueAccessToken(createUser());
        mvc.perform(get("/v1/clients").queryParam("query", "Aysel")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                        .header("X-Device-Id", "device-123456")
                        .header("Idempotency-Key", "idem-123456"))
                .andExpect(status().isOk());

        assertThat(output.getOut()).contains("\"path\":\"/v1/clients\"")
                .doesNotContain("Aysel").doesNotContain("query=")
                .doesNotContain(token).doesNotContain("device-123456").doesNotContain("idem-123456");
    }

    @Test
    void loginPasswordAndPhoneAreNotLogged(CapturedOutput output) throws Exception {
        mvc.perform(post("/v1/auth/login").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"phoneNumber\":\"+994501234567\",\"password\":\"Secret123\"}"))
                .andExpect(status().isNoContent());

        assertThat(output.getOut()).doesNotContain("Secret123").doesNotContain("501234567").contains("+99450***4567");
    }

    @Test
    void rawPhoneLoggedByMistakeIsMaskedByEncoder(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("unmasked phone {}", "+994551112233");
        assertThat(output.getOut()).doesNotContain("551112233").contains("+99455***2233");
    }

    @Test
    void accessLogHasTraceIdAndIpHashButNoRawIp(CapturedOutput output) throws Exception {
        mvc.perform(get("/v1/public/masters/aysel").with(request -> {
            request.setRemoteAddr("203.0.113.77");
            return request;
        })).andExpect(status().isOk());

        assertThat(output.getOut()).contains("\"ipHash\":\"").containsPattern("\"traceId\":\"[0-9a-f]{32}\"")
                .doesNotContain("203.0.113.77");
    }
}
