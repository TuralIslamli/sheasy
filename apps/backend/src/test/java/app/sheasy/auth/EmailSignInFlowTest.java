package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.within;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.auth.email.EmailMessage;
import app.sheasy.support.ErrorResponseContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.temporal.ChronoUnit;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-01 AC «Validation», «Core Logic» (sign-in part) and «API Contract» of the email endpoints. */
class EmailSignInFlowTest extends AuthIntegrationTest {

    private static final String IP = "203.0.113.10";

    @Autowired
    AccountCreationService accountCreation;

    // ── Validation ──

    static Stream<String> invalidEmails() {
        return Stream.of("aynur@", "aynur@gmail", "ayn ur@gmail.com", "aynur@gmaıl.com",
                "a".repeat(64) + "@" + "b".repeat(186) + ".com"); // 255 chars
    }

    @ParameterizedTest
    @MethodSource("invalidEmails")
    void invalidEmailIsValidationErrorOnEmail(String email) throws Exception {
        MvcResult result = start(email, IP);
        assertThat(result.getResponse().getStatus()).isEqualTo(400);
        JsonNode body = ErrorResponseContract.assertConforms(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
        assertThat(body.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(body.path("details").path("fields").path(0).path("field").asText()).isEqualTo("email");
        assertThat(stub().messages()).isEmpty();
    }

    @Test
    void emailIsTrimmedAndLowerCased() throws Exception {
        String local = "aynur" + UUID.randomUUID().toString().substring(0, 8);
        String challengeId = startOk("  " + local.substring(0, 1).toUpperCase() + local.substring(1) + "@Gmail.COM ", IP);
        String normalized = local + "@gmail.com";
        assertThat(stub().messagesTo(normalized)).hasSize(1);

        MvcResult verified = verify(challengeId, lastCode(normalized));
        assertThat(verified.getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, normalized)).isEqualTo(1);
    }

    @Test
    void unknownLocaleIsValidationError() throws Exception {
        MvcResult result = mvc.perform(post("/v1/auth/email/start").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"aynur@gmail.com\",\"locale\":\"tr\"}")).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(400);
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("VALIDATION_ERROR");
    }

    @ParameterizedTest
    @ValueSource(strings = {"12a456", "12345", "1234567"})
    void malformedCodeIsValidationError(String code) throws Exception {
        String challengeId = startOk(newEmail(), IP);
        MvcResult result = verify(challengeId, code);
        assertThat(result.getResponse().getStatus()).isEqualTo(400);
        JsonNode body = ErrorResponseContract.assertConforms(result.getResponse().getContentAsString());
        assertThat(body.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(body.path("details").path("fields").path(0).path("field").asText()).isEqualTo("code");
    }

    @Test
    void missingAcceptedTermsVersionIsValidationErrorAlsoForExistingUser() throws Exception {
        String email = newEmail();
        createUserWithEmail(email);
        String challengeId = startOk(email, IP);
        MvcResult result = mvc.perform(post("/v1/auth/email/verify").contentType(MediaType.APPLICATION_JSON)
                .content("{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + lastCode(email) + "\",\"locale\":\"az\","
                        + "\"acceptedPrivacyPolicyVersion\":\"2026-12-01\"}")).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(400);
        JsonNode body = ErrorResponseContract.assertConforms(result.getResponse().getContentAsString());
        assertThat(body.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(body.path("details").path("fields").path(0).path("field").asText()).isEqualTo("acceptedTermsVersion");
    }

    // ── Core logic ──

    @Test
    void newAddressGetsOneEmailWithCodeInBodyOnly() throws Exception {
        String email = newEmail();
        MvcResult result = start(email, IP);
        assertThat(result.getResponse().getStatus()).isEqualTo(202);
        JsonNode body = json(result);
        assertThat(body.path("expiresInSeconds").asInt()).isEqualTo(600);
        assertThat(body.path("resendAvailableInSeconds").asInt()).isEqualTo(60);
        assertThat(UUID.fromString(body.path("challengeId").asText())).isNotNull();

        List<EmailMessage> messages = stub().messagesTo(email);
        assertThat(messages).hasSize(1);
        assertThat(CODE.matcher(messages.get(0).textBody()).find()).isTrue();
        assertThat(CODE.matcher(messages.get(0).htmlBody()).find()).isTrue();
        assertThat(CODE.matcher(messages.get(0).subject()).find()).isFalse();
        assertThat(messages.get(0).subject()).isEqualTo("Sheasy təsdiq kodu");
        assertThat(messages.get(0).tag()).isEqualTo("sign_in");
    }

    @Test
    void existingAddressGetsTheSameAnswer() throws Exception {
        String existing = newEmail();
        createUserWithEmail(existing);
        String fresh = newEmail();

        MvcResult forExisting = start(existing, IP);
        MvcResult forNew = start(fresh, "203.0.113.11");

        assertThat(forExisting.getResponse().getStatus()).isEqualTo(forNew.getResponse().getStatus()).isEqualTo(202);
        assertThat(fieldNames(json(forExisting))).isEqualTo(fieldNames(json(forNew)));
        assertThat(stub().messagesTo(existing)).hasSize(1);
        assertThat(stub().messagesTo(fresh)).hasSize(1);
    }

    @Test
    void correctCodeForNewAddressCreatesTheAccount() throws Exception {
        String email = newEmail();
        Instant before = clock.instant().truncatedTo(ChronoUnit.MILLIS);
        JsonNode session = signIn(email, IP);

        assertThat(session.path("isNewUser").asBoolean()).isTrue();
        UUID userId = userIdByEmail(email);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, email)).isEqualTo(1);
        Map<String, Object> user = jdbc.queryForMap("SELECT * FROM users WHERE id = ?", userId);
        assertThat(user).containsEntry("terms_version", TERMS).containsEntry("privacy_policy_version", TERMS)
                .containsEntry("locale", "az").containsEntry("status", "active").containsEntry("email_is_private_relay", false);
        assertThat(instant(user.get("terms_accepted_at"))).isCloseTo(Instant.now(), within(10, ChronoUnit.SECONDS));
        // Leyla PROFILE-06 F-7: tokens_valid_after from the application clock, not DB now().
        assertThat(instant(user.get("tokens_valid_after"))).isBetween(before.minusMillis(1), clock.instant());

        Map<String, Object> business = jdbc.queryForMap("SELECT b.* FROM businesses b JOIN business_members m "
                + "ON m.business_id = b.id WHERE m.user_id = ? AND m.role = 'owner'", userId);
        assertThat((String) business.get("slug")).matches("^usta-[a-z0-9]{6}$");
        assertThat(business).containsEntry("contact_phone", null).containsEntry("display_name", null)
                .containsEntry("booking_enabled", true).containsEntry("timezone", "Asia/Baku")
                .containsEntry("subscription_tier", "free");
        assertThat(((Number) business.get("buffer_minutes")).intValue()).isZero();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM business_members WHERE user_id = ?", Integer.class, userId))
                .isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT source FROM business_slugs WHERE slug = ?", String.class, business.get("slug")))
                .isEqualTo("random");
        // signInMethods = ["email"]: no Google / Apple identity.
        assertThat(jdbc.queryForObject("SELECT count(*) FROM auth_identities WHERE user_id = ?", Integer.class, userId)).isZero();

        UUID businessId = (UUID) business.get("id");
        assertThat(eventIs(businessId, "account.created", "{\"method\":\"email\"}")).isTrue();
        assertThat(eventIs(businessId, "user.signed_in", "{\"method\":\"email\",\"isNewUser\":true}")).isTrue();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND properties::text LIKE ?",
                Integer.class, businessId, "%@%")).isZero();
    }

    @Test
    void correctCodeForExistingAddressSignsIn() throws Exception {
        String email = newEmail();
        UUID userId = createUserWithEmail(email);
        int users = count("users");
        int businesses = count("businesses");

        JsonNode session = signIn(email, IP);

        assertThat(session.path("isNewUser").asBoolean()).isFalse();
        assertThat(count("users")).isEqualTo(users);
        assertThat(count("businesses")).isEqualTo(businesses);
        assertThat(instant(jdbc.queryForObject("SELECT last_login_at FROM users WHERE id = ?", Object.class, userId)))
                .isCloseTo(Instant.now(), within(10, ChronoUnit.SECONDS));
        UUID businessId = jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ?", UUID.class, userId);
        assertThat(eventIs(businessId, "user.signed_in", "{\"method\":\"email\",\"isNewUser\":false}")).isTrue();
    }

    @Test
    void challengeIsSingleUse() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, IP);
        String code = lastCode(email);
        assertThat(verify(challengeId, code).getResponse().getStatus()).isEqualTo(200);
        assertError(verify(challengeId, code), 400, "OTP_EXPIRED");
    }

    @Test
    void codeExpiresAfter600Seconds() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, IP);
        clock.advance(Duration.ofSeconds(601));
        assertError(verify(challengeId, lastCode(email)), 400, "OTP_EXPIRED");
    }

    @Test
    void newCodeInvalidatesThePreviousOne() throws Exception {
        String email = newEmail();
        String first = startOk(email, IP);
        String firstCode = lastCode(email);
        clock.advance(Duration.ofSeconds(61));
        String second = startOk(email, IP);
        String secondCode = lastCode(email);

        assertError(verify(first, firstCode), 400, "OTP_EXPIRED");
        assertThat(verify(second, secondCode).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void outdatedLegalVersionsForNewAddressKeepTheChallengeValid() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, IP);
        String code = lastCode(email);

        MvcResult mismatch = verify(challengeId, code, "2025-01-01", VERIFY_IP);
        JsonNode error = assertError(mismatch, 400, "LEGAL_VERSION_MISMATCH");
        assertThat(error.path("details").path("termsVersion").asText()).isEqualTo(TERMS);
        assertThat(error.path("details").path("privacyPolicyVersion").asText()).isEqualTo(TERMS);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, email)).isZero();

        MvcResult retried = verify(challengeId, code);
        assertThat(retried.getResponse().getStatus()).isEqualTo(200);
        assertThat(json(retried).path("isNewUser").asBoolean()).isTrue();
    }

    @Test
    void outdatedLegalVersionsAreIgnoredForExistingUser() throws Exception {
        String email = newEmail();
        createUserWithEmail(email);
        String challengeId = startOk(email, IP);
        MvcResult result = verify(challengeId, lastCode(email), "2025-01-01", VERIFY_IP);
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(json(result).path("isNewUser").asBoolean()).isFalse();
    }

    @Test
    void tokensFollowTheSessionRules() throws Exception {
        String email = newEmail();
        JsonNode session = signIn(email, IP);
        assertThat(session.path("expiresInSeconds").asInt()).isEqualTo(900);
        assertThat(session.path("refreshExpiresInSeconds").asInt()).isEqualTo(2592000);
        assertThat(session.path("tokenType").asText()).isEqualTo("Bearer");

        String[] jwt = session.path("accessToken").asText().split("\\.");
        JsonNode header = JSON.readTree(Base64.getUrlDecoder().decode(jwt[0]));
        JsonNode payload = JSON.readTree(Base64.getUrlDecoder().decode(jwt[1]));
        assertThat(header.path("alg").asText()).isEqualTo("RS256");
        assertThat(header.path("kid").asText()).isNotBlank();
        assertThat(fieldNames(payload)).containsExactlyInAnyOrder("sub", "iat", "exp", "jti");
        assertThat(new String(Base64.getUrlDecoder().decode(jwt[1]), StandardCharsets.UTF_8)).doesNotContain(email)
                .doesNotContain("@");
        assertThat(payload.path("sub").asText()).isEqualTo(userIdByEmail(email).toString());

        mvc.perform(get("/v1/test/secure").header(HttpHeaders.AUTHORIZATION, "Bearer " + session.path("accessToken").asText()))
                .andExpect(result -> assertThat(result.getResponse().getStatus()).isEqualTo(200));
    }

    /** Parallel sign-up of one new address: the hook creates the user between the lookup and the insert. */
    @Test
    void parallelSignUpCreatesOneUserAndBothSucceed() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, IP);
        UUID[] winner = new UUID[1];
        creationHook.set(address -> winner[0] = accountCreation.create(
                new NewAccount(address, AppLocale.az, TERMS, TERMS, "email")));

        MvcResult result = verify(challengeId, lastCode(email));

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(winner[0]).isNotNull();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, email)).isEqualTo(1);
        assertThat(json(result).path("isNewUser").asBoolean()).isFalse();
        String sub = new String(Base64.getUrlDecoder().decode(json(result).path("accessToken").asText().split("\\.")[1]),
                StandardCharsets.UTF_8);
        assertThat(sub).contains(winner[0].toString());
    }

    private JsonNode assertError(MvcResult result, int status, String code) throws Exception {
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(status);
        JsonNode body = ErrorResponseContract.assertConforms(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
        assertThat(body.path("code").asText()).isEqualTo(code);
        return body;
    }

    private boolean eventIs(UUID businessId, String type, String properties) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT count(*) = 1 FROM domain_events WHERE business_id = ? "
                + "AND event_type = ? AND properties = ?::jsonb", Boolean.class, businessId, type, properties));
    }

    private int count(String table) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table, Integer.class);
    }

    private static List<String> fieldNames(JsonNode node) {
        List<String> names = new java.util.ArrayList<>();
        node.fieldNames().forEachRemaining(names::add);
        return names;
    }

    private static Instant instant(Object value) {
        if (value instanceof java.sql.Timestamp timestamp) {
            return timestamp.toInstant();
        }
        if (value instanceof OffsetDateTime offset) {
            return offset.toInstant();
        }
        throw new IllegalArgumentException("Not a timestamp: " + (value == null ? null : value.getClass()));
    }
}
