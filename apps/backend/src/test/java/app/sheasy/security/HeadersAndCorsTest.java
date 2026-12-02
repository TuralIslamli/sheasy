package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.support.IntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;

class HeadersAndCorsTest extends IntegrationTest {

    @Test
    void healthIsPublicAndHasNosniff() throws Exception {
        mvc.perform(get("/actuator/health"))
                .andExpect(status().isOk())
                .andExpect(header().string("X-Content-Type-Options", "nosniff"));
    }

    @Test
    void errorResponsesHaveNosniff() throws Exception {
        mvc.perform(get("/v1/test/secure")).andExpect(status().isUnauthorized())
                .andExpect(header().string("X-Content-Type-Options", "nosniff"));
        mvc.perform(get("/v1/public/nothing")).andExpect(status().isNotFound())
                .andExpect(header().string("X-Content-Type-Options", "nosniff"));
    }

    @Test
    void noHstsOutsideStgAndProd() throws Exception {
        mvc.perform(get("/actuator/health")).andExpect(header().doesNotExist("Strict-Transport-Security"));
    }

    @Test
    void preflightFromAllowedOriginGetsCorsHeaders() throws Exception {
        mvc.perform(options("/v1/public/masters/x")
                        .header(HttpHeaders.ORIGIN, "https://sheasy.az")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "POST")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_HEADERS, "Content-Type, Idempotency-Key, X-Device-Id"))
                .andExpect(status().isOk())
                .andExpect(header().string(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN, "https://sheasy.az"))
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_CREDENTIALS));
    }

    @Test
    void preflightFromOtherOriginGetsNoCorsHeaders() throws Exception {
        mvc.perform(options("/v1/public/masters/x")
                        .header(HttpHeaders.ORIGIN, "https://evil.example")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET"))
                .andExpect(status().isForbidden())
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }

    @Test
    void disallowedHeaderOrMethodIsRejected() throws Exception {
        mvc.perform(options("/v1/public/masters/x")
                        .header(HttpHeaders.ORIGIN, "https://sheasy.az")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "DELETE"))
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
        mvc.perform(options("/v1/public/masters/x")
                        .header(HttpHeaders.ORIGIN, "https://sheasy.az")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_HEADERS, "Authorization"))
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }

    @Test
    void internalKeyHeaderIsNotAllowedCrossOrigin() throws Exception {
        // BOOKING-01 rule 10: X-Internal-Key is server-side only.
        String allowed = mvc.perform(options("/v1/public/masters/x")
                        .header(HttpHeaders.ORIGIN, "https://sheasy.az")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_HEADERS, "X-Internal-Key"))
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN))
                .andReturn().getResponse().getHeader(HttpHeaders.ACCESS_CONTROL_ALLOW_HEADERS);
        assertThat(allowed == null ? "" : allowed).doesNotContainIgnoringCase("X-Internal-Key");
    }

    @Test
    void publicGetFromOtherOriginGetsNoCorsHeaders() throws Exception {
        mvc.perform(get("/v1/public/masters/x").header(HttpHeaders.ORIGIN, "https://evil.example"))
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }

    @Test
    void authenticatedRoutesHaveNoCors() throws Exception {
        mvc.perform(options("/v1/me")
                        .header(HttpHeaders.ORIGIN, "https://sheasy.az")
                        .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "GET"))
                .andExpect(header().doesNotExist(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN));
    }
}
