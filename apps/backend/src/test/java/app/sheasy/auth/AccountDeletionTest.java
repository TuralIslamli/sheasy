package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static app.sheasy.auth.EmailCodeLimitsTest.assertRateLimited;
import static app.sheasy.auth.EmailCodeLimitsTest.retryAfter;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.auth.email.EmailMessage;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders;

/** PROFILE-04: permanent account deletion (specs/tasks/R1/PROFILE-04-account-deletion.md). */
@ExtendWith(OutputCaptureExtension.class)
class AccountDeletionTest extends AuthIntegrationTest {

    static final String IP = "203.0.140.1";
    static final String NONCE = "n".repeat(40);
    static final String APPLE_TOKEN = "eyJhbGciOiJSUzI1NiJ9.appleTokenMarker.sig";
    static final String APPLE_CODE = "appleAuthCodeMarker";

    /** Every table that holds data of the user or the business (data-models §16, minus business_slugs). */
    static final List<String> BUSINESS_TABLES = List.of("businesses", "business_members", "working_days", "working_breaks",
            "days_off", "special_days", "special_day_breaks", "services", "clients", "appointments", "online_bookings", "business_entitlements", "domain_events");

    @Autowired
    SessionService sessions;

    @Autowired
    AccountDeletionService deletions;

    @AfterEach
    void restoreRedis() {
        swapRedis(redis);
    }

    // ── validation ──

    @Test
    void malformedOrAmbiguousBodiesAreValidationErrorsAndDeleteNothing() throws Exception {
        Account a = account();
        String id = UUID.randomUUID().toString();
        String apple = "\"appleIdentityToken\":\"" + APPLE_TOKEN + "\",\"authorizationCode\":\"c\",\"rawNonce\":\"" + NONCE + "\"";
        for (String body : List.of(
                "{\"code\":\"123456\"}",
                "{\"challengeId\":\"" + id + "\"}",
                "{\"challengeId\":\"" + id + "\",\"code\":\"12345\"}",
                "{\"challengeId\":\"not-a-uuid\",\"code\":\"123456\"}",
                "{\"challengeId\":\"" + id + "\",\"code\":123456}",
                "{\"challengeId\":\"" + id + "\",\"code\":\"123456\"," + apple + "}", // both variants
                "{\"challengeId\":\"" + id + "\",\"code\":\"123456\",\"appleIdentityToken\":\"x\"}",
                "{}", // neither
                "{\"challengeId\":\"" + id + "\",\"code\":\"123456\",\"extra\":1}", // unknown field
                "{\"appleIdentityToken\":\"t\",\"authorizationCode\":\"c\",\"rawNonce\":\"short\"}",
                "{\"appleIdentityToken\":\"" + "t".repeat(4097) + "\",\"authorizationCode\":\"c\",\"rawNonce\":\"" + NONCE + "\"}",
                "{\"appleIdentityToken\":\"t\",\"authorizationCode\":\"" + "c".repeat(1025) + "\",\"rawNonce\":\"" + NONCE + "\"}",
                "{\"appleIdentityToken\":\"t\",\"rawNonce\":\"" + NONCE + "\"}",
                "[]")) {
            assertError(delete(a.token(), body), 400, "VALIDATION_ERROR");
        }
        assertThat(userExists(a.id())).isTrue();
    }

    @Test
    void deletionCodeWithUnsupportedLocaleIsValidationError() throws Exception {
        Account a = account();
        assertError(post("/v1/me/deletion-code", a.token(), "{\"locale\":\"tr\"}"), 400, "VALIDATION_ERROR");
        assertError(post("/v1/me/deletion-code", a.token(), "{}"), 400, "VALIDATION_ERROR");
        assertThat(stub().messages()).isEmpty();
    }

    // ── core logic ──

    @Test
    void deletionCodeSendsOneAccountDeletionEmailToTheAccountAddress() throws Exception {
        Account a = account();

        MvcResult result = post("/v1/me/deletion-code", a.token(), "{\"locale\":\"ru\"}");

        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(202);
        JsonNode challenge = SpecSchemaContract.assertConforms("OtpChallengeResponse", body(result));
        assertThat(challenge.path("expiresInSeconds").asLong()).isEqualTo(600);
        assertThat(challenge.path("resendAvailableInSeconds").asLong()).isEqualTo(60);
        List<EmailMessage> sent = stub().messagesTo(a.email());
        assertThat(sent).hasSize(1);
        assertThat(sent.get(0).tag()).isEqualTo("account_deletion");
        assertThat(sent.get(0).subject()).isEqualTo("Удаление аккаунта Sheasy").doesNotContainPattern("[0-9]{6}");
        assertThat(sent.get(0).textBody()).startsWith("Код для удаления аккаунта: " + lastCode(a.email()))
                .contains("Если это были не вы");
        assertThat(stub().messages()).hasSize(1);
    }

    @Test
    void deletionRemovesEveryRowOfTheUserAndTheBusinessAndKeepsTheSlugsReserved() throws Exception {
        Account a = account();
        fillEveryTable(a);
        UUID business = businessOf(a.id());
        String random = currentSlug(business);
        String historical = "del-" + UUID.randomUUID().toString().substring(0, 8);
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", historical, business);

        redis.opsForValue().set("slugchk:" + a.id(), "1");

        MvcResult result = delete(a.token(), codeBody(requestCodeOk(a.token()), lastCode(a.email())));

        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(204);
        assertThat(result.getResponse().getContentAsByteArray()).isEmpty();
        for (String table : BUSINESS_TABLES) {
            String column = table.equals("businesses") ? "id" : "business_id";
            assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE " + column + " = ?", Integer.class, business))
                    .as(table).isZero();
        }
        for (String table : List.of("auth_identities", "devices", "business_members")) {
            assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE user_id = ?", Integer.class, a.id()))
                    .as(table).isZero();
        }
        assertThat(userExists(a.id())).isFalse();
        assertThat(jdbc.queryForList("SELECT business_id FROM business_slugs WHERE slug IN (?, ?)", random, historical))
                .hasSize(2).allSatisfy(row -> assertThat(row.get("business_id")).isNull());
        assertThat(redis.hasKey("rt:user:" + a.id())).isFalse();
        assertThat(redis.hasKey("otp:user:account_deletion:" + a.id())).isFalse();
        assertThat(redis.hasKey("slugchk:" + a.id())).isFalse();

        // Rule 7: public endpoints for any slug of the deleted business.
        for (String slug : List.of(random, historical)) {
            assertError(mvc.perform(get("/v1/public/masters/" + slug)).andReturn(), 404, "MASTER_NOT_FOUND");
        }
    }

    @Test
    void afterDeletionRefreshAndAccessTokensAreRejected() throws Exception {
        Account a = account();

        deleteOk(a);

        assertError(refresh(a.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertError(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + a.token())).andReturn(), 401,
                "UNAUTHORIZED");
    }

    @Test
    void theSameEmailSignsUpAgainAsANewUserWithANewSlugAndCannotTakeTheOldSlugs() throws Exception {
        Account a = account();
        UUID business = businessOf(a.id());
        String oldSlug = currentSlug(business);
        String historical = "del-" + UUID.randomUUID().toString().substring(0, 8);
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", historical, business);
        deleteOk(a);

        JsonNode session = signIn(a.email(), "203.0.140.2");

        assertThat(session.path("isNewUser").asBoolean()).isTrue();
        UUID fresh = userIdByEmail(a.email());
        assertThat(fresh).isNotEqualTo(a.id());
        String token = session.path("accessToken").asText();
        MvcResult me = mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
        assertThat(me.getResponse().getStatus()).isEqualTo(200);
        String newSlug = json(me).path("profile").path("slug").asText();
        assertThat(newSlug).isNotBlank().isNotEqualTo(oldSlug).isNotEqualTo(historical);

        for (String slug : List.of(oldSlug, historical)) {
            assertError(put("/v1/me/profile/slug", token, "{\"slug\":\"" + slug + "\"}"), 409, "SLUG_TAKEN");
        }
    }

    // ── error handling ──

    /** SUP-T8 (release-1 §6.15 rule 1b): 7 days after a change of email neither a code is sent nor anything deleted. */
    @Test
    void recentEmailChangeLocksBothEndpointsAndBothVariantsAndKeepsTheChallenge() throws Exception {
        Account a = account();
        String challengeId = requestCodeOk(a.token());
        String code = lastCode(a.email());
        int sent = stub().messages().size();
        Instant changedAt = clock.instant().minus(Duration.ofDays(6)).truncatedTo(ChronoUnit.MICROS); // Postgres rounds nanos
        logEmailChange(a.id(), changedAt.minus(Duration.ofDays(30))); // an older change does not move the date
        logEmailChange(a.id(), changedAt);
        String until = changedAt.plus(Duration.ofDays(7)).toString();

        JsonNode byCode = assertError(delete(a.token(), codeBody(challengeId, code)), 409, "DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        JsonNode newCode = assertError(post("/v1/me/deletion-code", a.token(), "{\"locale\":\"az\"}"), 409,
                "DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        JsonNode byApple = assertError(delete(a.token(), appleBody()), 409, "DELETE_LOCKED_RECENT_EMAIL_CHANGE");

        for (JsonNode error : List.of(byCode, newCode, byApple)) {
            assertThat(Instant.parse(error.path("details").path("lockedUntil").asText())).isEqualTo(Instant.parse(until));
        }
        assertThat(stub().messages()).hasSize(sent);
        assertThat(userExists(a.id())).isTrue();

        // The challenge was not consumed: once the lock is gone the same code deletes the account.
        jdbc.update("DELETE FROM email_change_log WHERE user_id = ?", a.id());
        assertThat(delete(a.token(), codeBody(challengeId, code)).getResponse().getStatus()).isEqualTo(204);
    }

    @Test
    void emailChangeOlderThanSevenDaysDoesNotLock() throws Exception {
        Account a = account();
        logEmailChange(a.id(), clock.instant().minus(Duration.ofDays(7)).minusSeconds(60));

        deleteOk(a);

        assertThat(userExists(a.id())).isFalse();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM email_change_log WHERE user_id = ?", Integer.class, a.id()))
                .as("rows go with the account").isZero();
    }

    @Test
    void emailChangeOfAnotherUserDoesNotLock() throws Exception {
        Account a = account();
        Account other = account();
        logEmailChange(other.id(), clock.instant());

        deleteOk(a);
    }

    @Test
    void wrongCodeIsInvalidThenLockedAndNothingIsDeleted() throws Exception {
        Account a = account();
        String challengeId = requestCodeOk(a.token());
        String bad = wrong(lastCode(a.email()));

        JsonNode first = assertError(delete(a.token(), codeBody(challengeId, bad)), 400, "OTP_INVALID");
        assertThat(first.path("details").path("attemptsLeft").asInt()).isEqualTo(2);
        assertError(delete(a.token(), codeBody(challengeId, bad)), 400, "OTP_INVALID");
        MvcResult third = delete(a.token(), codeBody(challengeId, bad));

        assertRateLimited(third, "OTP_ATTEMPTS_EXCEEDED");
        assertThat(retryAfter(third)).isBetween(590L, 600L);
        // Even the right code is refused now: the lock is checked first (data-models §14, atomic check step 1).
        assertRateLimited(delete(a.token(), codeBody(challengeId, lastCode(a.email()))), "OTP_ATTEMPTS_EXCEEDED");
        assertThat(userExists(a.id())).isTrue();
    }

    @Test
    void challengeOfAnotherUserOrASignInChallengeIsExpiredAndNothingIsDeleted() throws Exception {
        Account a = account();
        Account other = account();
        String foreign = requestCodeOk(other.token());

        assertError(delete(a.token(), codeBody(foreign, lastCode(other.email()))), 400, "OTP_EXPIRED");

        String signInChallenge = startOk(a.email(), "203.0.140.3"); // sign_in challenge of the same address
        assertError(delete(a.token(), codeBody(signInChallenge, lastCode(a.email()))), 400, "OTP_EXPIRED");
        assertThat(userExists(a.id())).isTrue();
        assertThat(userExists(other.id())).isTrue();
    }

    @Test
    void sixthDeletionCodeRequestInADayIsSendLimit() throws Exception {
        Account a = account();
        for (int i = 0; i < 5; i++) {
            requestCodeOk(a.token());
            clock.advance(Duration.ofSeconds(61));
        }

        assertRateLimited(post("/v1/me/deletion-code", a.token(), "{\"locale\":\"az\"}"), "OTP_SEND_LIMIT");
        assertThat(stub().messagesTo(a.email())).hasSize(5);
    }

    @Test
    void secondRequestWithinTheCooldownIsTooEarly() throws Exception {
        Account a = account();
        requestCodeOk(a.token());

        assertRateLimited(post("/v1/me/deletion-code", a.token(), "{\"locale\":\"az\"}"), "OTP_RESEND_TOO_EARLY");
    }

    @Test
    void providerFailureIsEmailSendFailed() throws Exception {
        Account a = account();
        stub().setFailing(true);

        assertError(post("/v1/me/deletion-code", a.token(), "{\"locale\":\"az\"}"), 503, "EMAIL_SEND_FAILED");
    }

    @Test
    void appleVariantWithoutAnAppleIdentityIsReauthFailed(CapturedOutput output) throws Exception {
        Account a = account();
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), a.id(), "g-" + a.id());
        String body = appleBody();
        SpecSchemaContract.assertConforms("DeleteAccountByAppleRequest", body);

        assertError(delete(a.token(), body), 400, "REAUTH_FAILED");

        assertThat(output.getOut()).contains("deletion_reauth_failed reason=no_identity userId=" + a.id());
        assertThat(userExists(a.id())).isTrue();
    }

    /** Until AUTH-02 an Apple identity cannot be created; if one exists, the Apple variant fails closed. */
    @Test
    void appleVariantWithAnAppleIdentityFailsClosedUntilAuth02() throws Exception {
        Account a = account();
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'apple', ?)",
                UUID.randomUUID(), a.id(), "S1-" + a.id());

        assertError(delete(a.token(), appleBody()), 503, "PROVIDER_UNAVAILABLE");
        assertThat(userExists(a.id())).isTrue();
    }

    @Test
    void twentyFirstAppleConfirmationFromOneIpIsRateLimited() throws Exception {
        Account a = account();
        for (int i = 0; i < 20; i++) {
            assertError(delete(a.token(), appleBody(), "203.0.140.20"), 400, "REAUTH_FAILED");
        }

        assertRateLimited(delete(a.token(), appleBody(), "203.0.140.20"), "RATE_LIMITED");
        assertError(delete(a.token(), appleBody(), "203.0.140.21"), 400, "REAUTH_FAILED"); // another IP
    }

    @Test
    void twoParallelDeletionsWithTheCorrectCodeDeleteOnce() throws Exception {
        Account a = account();
        String body = codeBody(requestCodeOk(a.token()), lastCode(a.email()));

        List<MvcResult> results = EmailCodeConcurrencyTest.parallel(2, () -> delete(a.token(), body));

        List<Integer> statuses = results.stream().map(r -> r.getResponse().getStatus()).toList();
        assertThat(statuses).containsOnlyOnce(204);
        for (MvcResult result : results) {
            int status = result.getResponse().getStatus();
            if (status != 204) {
                assertThat(json(result).path("code").asText()).isIn("OTP_EXPIRED", "UNAUTHORIZED");
                assertThat(status).isIn(400, 401);
            }
        }
        assertThat(userExists(a.id())).isFalse();
    }

    /** Leyla L-2: an email change committed while the in-app deletion waits for the user row locks the deletion. */
    @Test
    void emailChangeCommittedWhileInAppDeletionWaitsForTheRowLocksIt() throws Exception {
        Account a = account();
        String body = codeBody(requestCodeOk(a.token()), lastCode(a.email()));
        CompletableFuture<MvcResult> deletion = new CompletableFuture<>();

        holdingUserRow(a.id(), () -> logEmailChange(a.id(), clock.instant()), () -> {
            CompletableFuture.runAsync(() -> {
                try {
                    deletion.complete(delete(a.token(), body));
                } catch (Throwable e) {
                    deletion.completeExceptionally(e);
                }
            });
            awaitLockWaiter(jdbc);
        });

        assertError(deletion.get(10, TimeUnit.SECONDS), 409, "DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        assertThat(userExists(a.id())).isTrue();
    }

    /** Leyla L-2, support variant (SUP-T4 uses the same delete transaction). */
    @Test
    void emailChangeCommittedWhileSupportDeletionWaitsForTheRowLocksIt() throws Exception {
        Account a = account();
        CompletableFuture<AccountDeletionService.Deletion> deletion = new CompletableFuture<>();

        holdingUserRow(a.id(), () -> logEmailChange(a.id(), clock.instant()), () -> {
            CompletableFuture.runAsync(() -> {
                try {
                    deletion.complete(deletions.deleteBySupport(a.id(), () -> { }));
                } catch (Throwable e) {
                    deletion.completeExceptionally(e);
                }
            });
            awaitLockWaiter(jdbc);
        });

        assertThatThrownBy(() -> deletion.get(10, TimeUnit.SECONDS)).cause().isInstanceOfSatisfying(ApiException.class,
                e -> assertThat(e.code()).isEqualTo(ErrorCode.DELETE_LOCKED_RECENT_EMAIL_CHANGE));
        assertThat(userExists(a.id())).isTrue();
    }

    @Test
    void withoutBearerBothEndpointsAreUnauthorized() throws Exception {
        assertError(post("/v1/me/deletion-code", null, "{\"locale\":\"az\"}"), 401, "UNAUTHORIZED");
        assertError(delete(null, codeBody(UUID.randomUUID().toString(), "123456")), 401, "UNAUTHORIZED");
    }

    /** Rule 5: Redis down after commit (4 attempts) → still 204; without the users row every token is already dead. */
    @Test
    void redisFailureAfterCommitStillDeletesAndTokensAreRejected(CapturedOutput output) throws Exception {
        Account a = account();
        String body = codeBody(requestCodeOk(a.token()), lastCode(a.email()));
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        swapRedis(down);

        MvcResult result = delete(a.token(), body);

        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(204);
        Mockito.verify(down, Mockito.times(4)).opsForZSet();
        swapRedis(redis);
        assertThat(output.getOut()).contains("account_deletion_redis_cleanup_failed userId=" + a.id());
        assertThat(userExists(a.id())).isFalse();
        assertThat(redis.hasKey("rt:user:" + a.id())).isTrue(); // left behind, but unusable (D-83)
        assertError(refresh(a.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
    }

    // ── security ──

    @Test
    void logsHoldOnlyIdsForBothVariants(CapturedOutput output) throws Exception {
        Account a = account();
        fillEveryTable(a);
        UUID business = businessOf(a.id());
        assertError(delete(a.token(), appleBody()), 400, "REAUTH_FAILED");
        String challengeId = requestCodeOk(a.token());
        String code = lastCode(a.email());

        assertThat(delete(a.token(), codeBody(challengeId, code)).getResponse().getStatus()).isEqualTo(204);

        String logs = output.getAll();
        assertThat(logs).contains("user_deleted userId=" + a.id() + " businessId=" + business);
        assertThat(Pattern.compile("(?<![0-9])" + code + "(?![0-9])").matcher(logs).find()).as("code in logs").isFalse();
        assertThat(logs).doesNotContain(a.email()).doesNotContain("appleTokenMarker")
                .doesNotContain(APPLE_CODE).doesNotContain(NONCE).doesNotContain("Aysel").doesNotContain(a.refreshToken());
    }

    @Test
    void codeRequestBodyMatchesTheSpec() throws Exception {
        SpecSchemaContract.assertConforms("DeleteAccountByCodeRequest", codeBody(UUID.randomUUID().toString(), "123456"));
    }

    // ── helpers ──

    record Account(UUID id, String email, String token, String refreshToken) {
    }

    Account account() {
        String email = newEmail();
        UUID id = createUserWithEmail(email);
        SessionService.Tokens tokens = sessions.issue(id);
        return new Account(id, email, tokens.accessToken(), tokens.refreshToken());
    }

    void deleteOk(Account a) throws Exception {
        MvcResult result = delete(a.token(), codeBody(requestCodeOk(a.token()), lastCode(a.email())));
        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(204);
    }

    String requestCodeOk(String token) throws Exception {
        MvcResult result = post("/v1/me/deletion-code", token, "{\"locale\":\"az\"}");
        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(202);
        return SpecSchemaContract.assertConforms("OtpChallengeResponse", body(result)).path("challengeId").asText();
    }

    static String codeBody(String challengeId, String code) {
        return "{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code + "\"}";
    }

    static String appleBody() {
        return "{\"appleIdentityToken\":\"" + APPLE_TOKEN + "\",\"authorizationCode\":\"" + APPLE_CODE + "\",\"rawNonce\":\""
                + NONCE + "\"}";
    }

    /** One row in every table that belongs to the business or to the user (as SchemaMigrationTest.fullFixture). */
    void fillEveryTable(Account a) {
        UUID business = businessOf(a.id());
        UUID client = UUID.randomUUID();
        UUID service = UUID.randomUUID();
        UUID appointment = UUID.randomUUID();
        // FB-11: the address goes with the account (the businesses row is deleted).
        jdbc.update("UPDATE businesses SET address = 'Nizami küç. 5' WHERE id = ?", business);
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, 1, '09:00', '18:00')", business);
        jdbc.update("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (?, ?, 1, '13:00', '14:00')",
                UUID.randomUUID(), business);
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (?, ?, '2027-01-01', '2027-01-05')",
                UUID.randomUUID(), business);
        jdbc.update("INSERT INTO special_days (business_id, local_date, start_time, end_time) VALUES (?, '2027-01-06', '09:00', '18:00')", business);
        jdbc.update("INSERT INTO special_day_breaks (id, business_id, local_date, start_time, end_time) VALUES (?, ?, '2027-01-06', '13:00', '14:00')",
                UUID.randomUUID(), business);
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, 'Manicure', 30, 20)",
                service, business);
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Aysel')", client, business);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, starts_at, "
                + "ends_at, source) VALUES (?, ?, ?, ?, 'Manicure', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'online')",
                appointment, business, client, service);
        jdbc.update("INSERT INTO online_bookings (appointment_id, business_id, client_phone_hash, locale, consent_accepted_at, "
                + "privacy_policy_version) VALUES (?, ?, repeat('a', 64), 'az', now(), '2026-12-01')", appointment, business);
        // CLIENT-02 S21: an online appointment whose client was deleted.
        UUID withoutClient = UUID.randomUUID();
        jdbc.update("INSERT INTO appointments (id, business_id, service_name, duration_minutes, starts_at, ends_at, source) "
                + "VALUES (?, ?, 'Manicure', 30, '2026-11-01T10:00:00Z', '2026-11-01T10:30:00Z', 'online')", withoutClient, business);
        jdbc.update("INSERT INTO online_bookings (appointment_id, business_id, locale, consent_accepted_at, privacy_policy_version) "
                + "VALUES (?, ?, 'az', now(), '2026-12-01')", withoutClient, business);
        jdbc.update("INSERT INTO business_entitlements (business_id, feature_key, source) VALUES (?, 'seats', 'grant')", business);
        jdbc.update("INSERT INTO domain_events (id, business_id, actor_user_id, event_type) VALUES (?, ?, ?, 'onboarding.completed')",
                UUID.randomUUID(), business, a.id());
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), a.id(), "g-" + a.id());
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'android')", UUID.randomUUID(), a.id(),
                "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
        for (String table : BUSINESS_TABLES) {
            String column = table.equals("businesses") ? "id" : "business_id";
            assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE " + column + " = ?", Integer.class, business))
                    .as(table).isPositive();
        }
    }

    void logEmailChange(UUID user, Instant at) {
        jdbc.update("INSERT INTO email_change_log (id, user_id, changed_at, old_email_hash, new_email_hash) "
                + "VALUES (?, ?, ?, repeat('a', 64), repeat('b', 64))", UUID.randomUUID(), user, Timestamp.from(at));
    }

    UUID businessOf(UUID user) {
        return jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ? AND role = 'owner'", UUID.class, user);
    }

    String currentSlug(UUID business) {
        return jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
    }

    boolean userExists(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM users WHERE id = ?", Integer.class, user) == 1;
    }

    /** Swaps Redis inside the shared SessionService bean (no extra Spring context, as LogoutAllRedisFailureTest). */
    private void swapRedis(StringRedisTemplate template) {
        Object target = AopTestUtils.getTargetObject(sessions); // Object: otherwise javac picks setField(Class, ...)
        ReflectionTestUtils.setField(target, "redis", template);
    }

    MvcResult post(String path, String token, String content) throws Exception {
        return send(MockMvcRequestBuilders.post(path), token, content, IP);
    }

    MvcResult put(String path, String token, String content) throws Exception {
        return send(MockMvcRequestBuilders.put(path), token, content, IP);
    }

    MvcResult delete(String token, String content) throws Exception {
        return delete(token, content, IP);
    }

    MvcResult delete(String token, String content, String ip) throws Exception {
        return send(MockMvcRequestBuilders.delete("/v1/me"), token, content, ip);
    }

    private MvcResult send(MockHttpServletRequestBuilder request, String token, String content, String ip) throws Exception {
        request.contentType(MediaType.APPLICATION_JSON).content(content);
        if (token != null) {
            request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        }
        return mvc.perform(request.with(r -> {
            r.setRemoteAddr(ip);
            return r;
        })).andReturn();
    }

    MvcResult refresh(String refreshToken) throws Exception {
        return mvc.perform(MockMvcRequestBuilders.post("/v1/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}")).andReturn();
    }
}
