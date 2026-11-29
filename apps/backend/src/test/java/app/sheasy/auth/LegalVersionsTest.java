package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-01 rule 18: {@code GET /v1/public/legal}. */
class LegalVersionsTest extends AuthIntegrationTest {

    @Test
    void returnsConfiguredVersionsAndIsCacheable() throws Exception {
        MvcResult result = mvc.perform(get("/v1/public/legal")).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).isEqualTo("max-age=300, public");
        JsonNode body = SpecSchemaContract.assertConforms("LegalVersions", body(result));
        assertThat(body.path("termsVersion").asText()).isEqualTo("2026-12-01");
        assertThat(body.path("privacyPolicyVersion").asText()).isEqualTo("2026-12-01");
    }

    @Test
    void isRateLimitedPerIpAt120PerMinute() throws Exception {
        for (int i = 0; i < 120; i++) {
            assertThat(legal("198.19.0.1").getResponse().getStatus()).isEqualTo(200);
        }
        MvcResult limited = legal("198.19.0.1");
        assertThat(limited.getResponse().getStatus()).isEqualTo(429);
        assertThat(ErrorResponseContract.assertConforms(limited.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("RATE_LIMITED");
        assertThat(legal("198.19.0.2").getResponse().getStatus()).isEqualTo(200);
    }

    private MvcResult legal(String ip) throws Exception {
        return mvc.perform(get("/v1/public/legal").with(request -> {
            request.setRemoteAddr(ip);
            return request;
        })).andReturn();
    }
}
