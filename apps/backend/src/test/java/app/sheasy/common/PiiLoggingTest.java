package app.sheasy.common;

import static net.logstash.logback.argument.StructuredArguments.kv;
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
        java.util.UUID user = createUser();
        createBusiness(user);
        String token = jwtService.issueAccessToken(user);
        mvc.perform(get("/v1/clients").queryParam("query", "Aysel")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                        .header("X-Device-Id", "device-123456")
                        .header("Idempotency-Key", "idem-123456"))
                .andExpect(status().isOk());

        assertThat(output.getOut()).contains("\"path\":\"/v1/clients\"")
                .doesNotContain("Aysel").doesNotContain("query=")
                .doesNotContain(token).doesNotContain("device-123456").doesNotContain("idem-123456");
    }

    /** Real AUTH-01 endpoint (the AUTH-00 stand-in is gone): the body is not logged, the address only masked. */
    @Test
    void signInBodyIsNotLoggedAndEmailIsMasked(CapturedOutput output) throws Exception {
        String email = "aynur" + java.util.UUID.randomUUID().toString().substring(0, 8) + "@gmail.com";
        mvc.perform(post("/v1/auth/email/start").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"" + email + "\",\"locale\":\"az\"}")
                        .with(request -> {
                            request.setRemoteAddr("192.0.2." + (1 + new java.util.Random().nextInt(250)));
                            return request;
                        }))
                .andExpect(status().isAccepted());

        assertThat(output.getOut()).doesNotContain(email).doesNotContain("aynur").contains("a***@gmail.com")
                .contains("\"path\":\"/v1/auth/email/start\"");
    }

    /** PROFILE-06 AC Security: email in a structured field, in a placeholder and in free text. */
    @Test
    void emailIsMaskedInStructuredFieldAndFreeText(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("code sent to {}", kv("email", "aynur@gmail.com"));
        LoggerFactory.getLogger("app.sheasy.test").info("free text with aynur@gmail.com and Leyla.Q+x@mail.example.az");
        assertThat(output.getOut()).doesNotContain("aynur@gmail.com").doesNotContain("ynur@")
                .doesNotContain("eyla.Q+x@")
                .contains("code sent to email=***").contains("\"email\":\"***\"")
                .contains("free text with a***@gmail.com and L***@mail.example.az");
    }

    /** Leyla PROFILE-06 F-2: local parts may start with . _ % + - (they pass the Email pattern). */
    @Test
    void emailsStartingWithSymbolsAreMasked(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("addresses _aynur@gmail.com .ali@mail.ru +x1@mail.az -y2@mail.az %z3@mail.az");
        assertThat(output.getOut()).doesNotContain("aynur@").doesNotContain("ali@").doesNotContain("x1@")
                .doesNotContain("y2@").doesNotContain("z3@")
                .contains("addresses _***@gmail.com .***@mail.ru +***@mail.az -***@mail.az %***@mail.az");
    }

    @Test
    void notAnAddressIsLeftAsIs(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("values a@b x@localhost traceId=ab12@x");
        assertThat(output.getOut()).contains("values a@b x@localhost traceId=ab12@x");
    }

    /**
     * Leyla PROFILE-06 F-1: masking regexes run on attacker-controlled strings (request path in the access log). 8 KB+
     * hostile values on a 256 KB stack must be logged and masked, not end in StackOverflowError.
     */
    @Test
    void hostileValuesAreLoggedAndMaskedOnSmallStack(CapturedOutput output) throws Exception {
        String hostileEmail = "a@" + "a.".repeat(4000) + "1";
        String hostilePhone = "+994501234567".repeat(700);
        Throwable[] failure = new Throwable[1];
        Thread thread = new Thread(null, () -> {
            try {
                LoggerFactory.getLogger("app.sheasy.test").info("hostile email {} {}", hostileEmail, kv("path", "/v1/public/masters/" + hostileEmail));
                LoggerFactory.getLogger("app.sheasy.test").info("hostile phone {}", hostilePhone);
            } catch (Throwable t) {
                failure[0] = t;
            }
        }, "small-stack-logger", 256 * 1024);
        thread.start();
        thread.join();

        assertThat(failure[0]).isNull();
        assertThat(output.getOut()).contains("hostile email a***@a.a.a.").doesNotContain("hostile email a@")
                .contains("\"path\":\"/v1/public/masters/a***@a.a.").contains("hostile phone ")
                .doesNotContain("hostile phone +994501234567");
    }

    @Test
    void socialSignInSecretsAreMaskedInFieldAndMessage(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("social {} {} {} {} {} {} {}", kv("idToken", "IdTokMarker1"),
                kv("identityToken", "IdentMarker2"), kv("authorizationCode", "AuthCodeMarker3"), kv("rawNonce", "NonceMarker4"),
                kv("apple_refresh_token_enc", "EncMarker5"), kv("newEmail", "NewMailMarker6"), kv("deviceId", "DevMarker7"));
        assertThat(output.getOut()).doesNotContain("IdTokMarker1").doesNotContain("IdentMarker2")
                .doesNotContain("AuthCodeMarker3").doesNotContain("NonceMarker4").doesNotContain("EncMarker5")
                .doesNotContain("NewMailMarker6").doesNotContain("DevMarker7").contains("\"apple_refresh_token_enc\":\"***\"");
    }

    @Test
    void rawPhoneLoggedByMistakeIsMaskedByEncoder(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("unmasked phone {}", "+994551112233");
        assertThat(output.getOut()).doesNotContain("551112233").contains("+99455***2233");
    }

    @Test
    void phonesWithoutPlusOrWithTrunkZeroAreMasked(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("numbers {} {} {}", "994501112233", "0707654321", "+994551234455");
        assertThat(output.getOut()).doesNotContain("501112233").doesNotContain("707654321").doesNotContain("551234455")
                .contains("99450***2233").contains("070***4321").contains("+99455***4455");
    }

    @Test
    void identifiersThatContainDigitRunsAreNotMasked(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("ids {} {}", "a0501234567b", "4bf92f3577b34da6a3ce929d0e0e4736");
        assertThat(output.getOut()).contains("a0501234567b").contains("4bf92f3577b34da6a3ce929d0e0e4736");
    }

    @Test
    void sensitiveStructuredArgumentInPlaceholderIsMaskedInMessageAndField(CapturedOutput output) {
        LoggerFactory.getLogger("app.sheasy.test").info("booking for {} {}", kv("clientName", "AyselMarkerK2"), kv("status", "ok"));
        assertThat(output.getOut()).doesNotContain("AyselMarkerK2")
                .contains("booking for clientName=*** status=ok").contains("\"clientName\":\"***\"");
    }

    @Test
    void accessLogHasTraceIdAndIpHashButNoRawIp(CapturedOutput output) throws Exception {
        mvc.perform(get("/v1/public/masters/aysel").with(request -> {
            request.setRemoteAddr("203.0.113.77");
            return request;
        })).andExpect(status().isNotFound());

        assertThat(output.getOut()).contains("\"ipHash\":\"").containsPattern("\"traceId\":\"[0-9a-f]{32}\"")
                .doesNotContain("203.0.113.77");
    }
}
