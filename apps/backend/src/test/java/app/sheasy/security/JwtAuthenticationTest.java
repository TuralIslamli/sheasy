package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import io.jsonwebtoken.Jwts;
import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.PrivateKey;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.List;
import java.util.UUID;
import javax.crypto.spec.SecretKeySpec;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;

/** AC Security: 401 for missing / HS256 / expired / wrong kid / deleted user / iat before {@code tokens_valid_after}. */
class JwtAuthenticationTest extends IntegrationTest {

    private static final String SECURE = "/v1/test/secure";

    @Autowired
    JwtKeys keys;

    @Autowired
    JwtService jwtService;

    @Test
    void validTokenIsAcceptedAndResponseIsNotCached() throws Exception {
        mvc.perform(get(SECURE).header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(createUser())))
                .andExpect(status().isOk())
                .andExpect(header().string(HttpHeaders.CACHE_CONTROL, "no-store"))
                .andExpect(header().string("X-Content-Type-Options", "nosniff"));
    }

    @Test
    void missingAuthorizationIsUnauthorized() throws Exception {
        expectUnauthorized(mvc.perform(get(SECURE)));
    }

    @Test
    void malformedTokenIsUnauthorized() throws Exception {
        expectUnauthorized(withToken("not-a-jwt"));
        expectUnauthorized(mvc.perform(get(SECURE).header(HttpHeaders.AUTHORIZATION, "Basic dXNlcjpwYXNz")));
    }

    @Test
    void hs256TokenIsUnauthorized() throws Exception {
        byte[] secret = new byte[32];
        new SecureRandom().nextBytes(secret);
        String token = Jwts.builder().header().keyId(keys.kid()).and()
                .subject(createUser().toString()).issuedAt(new Date()).expiration(Date.from(Instant.now().plusSeconds(900)))
                .signWith(new SecretKeySpec(secret, "HmacSHA256"), Jwts.SIG.HS256).compact();
        expectUnauthorized(withToken(token));
    }

    @Test
    void hs256TokenSignedWithPublicKeyBytesIsUnauthorized() throws Exception {
        // Classic RS256 → HS256 confusion attack: HMAC keyed with the public key.
        String token = Jwts.builder().header().keyId(keys.kid()).and()
                .subject(createUser().toString()).issuedAt(new Date()).expiration(Date.from(Instant.now().plusSeconds(900)))
                .signWith(new SecretKeySpec(keys.publicKey().getEncoded(), "HmacSHA256"), Jwts.SIG.HS256).compact();
        expectUnauthorized(withToken(token));
    }

    @Test
    void unsignedTokenIsUnauthorized() throws Exception {
        Base64.Encoder b64 = Base64.getUrlEncoder().withoutPadding();
        long now = Instant.now().getEpochSecond();
        String header = b64.encodeToString("{\"alg\":\"none\",\"kid\":\"test-kid\"}".getBytes(StandardCharsets.UTF_8));
        String claims = b64.encodeToString(("{\"sub\":\"" + createUser() + "\",\"iat\":" + now + ",\"exp\":" + (now + 900) + "}")
                .getBytes(StandardCharsets.UTF_8));
        expectUnauthorized(withToken(header + "." + claims + "."));
    }

    @Test
    void expiredTokenIsUnauthorized() throws Exception {
        Instant issued = Instant.now().minusSeconds(3600);
        expectUnauthorized(withToken(rs256(keys.privateKey(), keys.kid(), createUser(), issued, issued.plusSeconds(900))));
    }

    @Test
    void wrongKidIsUnauthorized() throws Exception {
        Instant now = Instant.now();
        expectUnauthorized(withToken(rs256(keys.privateKey(), "other-kid", createUser(), now, now.plusSeconds(900))));
    }

    @Test
    void tokenSignedByAnotherKeyIsUnauthorized() throws Exception {
        KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
        generator.initialize(2048);
        KeyPair other = generator.generateKeyPair();
        Instant now = Instant.now();
        expectUnauthorized(withToken(rs256(other.getPrivate(), keys.kid(), createUser(), now, now.plusSeconds(900))));
    }

    @Test
    void deletedUserIsUnauthorized() throws Exception {
        UUID user = createUser();
        String token = jwtService.issueAccessToken(user);
        jdbc.update("DELETE FROM users WHERE id = ?", user);
        expectUnauthorized(withToken(token));
        expectUnauthorized(withToken(jwtService.issueAccessToken(UUID.randomUUID())));
    }

    @Test
    void tokenIssuedBeforeTokensValidAfterIsUnauthorized() throws Exception {
        UUID user = createUser("now()");
        Instant issued = Instant.now().minusSeconds(60);
        expectUnauthorized(withToken(rs256(keys.privateKey(), keys.kid(), user, issued, issued.plusSeconds(900))));
    }

    @Test
    void tokenIssuedInTheSameSecondAsTokensValidAfterIsAccepted() throws Exception {
        // tokens_valid_after is truncated to seconds before the comparison (D-48, release-1 §6.4).
        UUID user = createUser("date_trunc('second', now()) + interval '0.9 second'");
        Instant issued = Instant.ofEpochSecond(jdbc.queryForObject(
                "SELECT extract(epoch FROM date_trunc('second', tokens_valid_after))::bigint FROM users WHERE id = ?",
                Long.class, user));
        mvc.perform(get(SECURE).header(HttpHeaders.AUTHORIZATION,
                        "Bearer " + rs256(keys.privateKey(), keys.kid(), user, issued, Instant.now().plusSeconds(900))))
                .andExpect(status().isOk());
    }

    @Test
    void tokenIssuedOneSecondBeforeTokensValidAfterIsUnauthorized() throws Exception {
        UUID user = createUser("date_trunc('second', now())");
        Instant validAfter = Instant.ofEpochSecond(jdbc.queryForObject(
                "SELECT extract(epoch FROM tokens_valid_after)::bigint FROM users WHERE id = ?", Long.class, user));
        expectUnauthorized(withToken(rs256(keys.privateKey(), keys.kid(), user, validAfter.minusSeconds(1),
                Instant.now().plusSeconds(900))));
    }

    @Test
    void logoutRequiresAuthentication() throws Exception {
        expectUnauthorized(mvc.perform(post("/v1/auth/logout")));
    }

    @Test
    void unknownAuthRouteRequiresAuthentication() throws Exception {
        // Allow-list (TECH-01 review п.1): a new route under /v1/auth/ is protected unless listed as public.
        expectUnauthorized(mvc.perform(post("/v1/auth/sessions")));
        expectUnauthorized(mvc.perform(get("/v1/auth/email")));
    }

    @Test
    void publicAuthRoutesDoNotRequireAuthentication() throws Exception {
        for (String path : List.of("/v1/auth/email/start", "/v1/auth/email/verify", "/v1/auth/google", "/v1/auth/apple",
                "/v1/auth/refresh")) {
            // No handler yet (AUTH-01…03) except the probe: anything but 401 proves the route is public.
            int status = mvc.perform(post(path).contentType("application/json").content("{}")
                    .header(HttpHeaders.AUTHORIZATION, "Bearer broken")).andReturn().getResponse().getStatus();
            assertThat(status).as(path).isNotEqualTo(401);
        }
    }

    @Test
    void publicRoutesDoNotRequireAuthentication() throws Exception {
        mvc.perform(get("/actuator/health")).andExpect(status().isOk());
        // Unknown slug: the handler answers 404, not the security layer 401.
        mvc.perform(get("/v1/public/masters/aysel")).andExpect(status().isNotFound());
        // An invalid token on a public route is ignored, not rejected.
        mvc.perform(get("/v1/public/masters/aysel").header(HttpHeaders.AUTHORIZATION, "Bearer broken")).andExpect(status().isNotFound());
    }

    private ResultActions withToken(String token) throws Exception {
        return mvc.perform(get(SECURE).header(HttpHeaders.AUTHORIZATION, "Bearer " + token));
    }

    private static void expectUnauthorized(ResultActions actions) throws Exception {
        MvcResult result = actions.andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.CACHE_CONTROL, "no-store"))
                .andReturn();
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("UNAUTHORIZED");
    }

    private static String rs256(PrivateKey key, String kid, UUID subject, Instant issuedAt, Instant expiresAt) {
        return Jwts.builder().header().keyId(kid).and()
                .subject(subject.toString()).issuedAt(Date.from(issuedAt)).expiration(Date.from(expiresAt))
                .id(UUID.randomUUID().toString())
                .signWith(key, Jwts.SIG.RS256).compact();
    }
}
