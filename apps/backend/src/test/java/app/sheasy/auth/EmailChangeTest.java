package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertError;
import static app.sheasy.auth.EmailCodeLimitsTest.assertRateLimited;
import static app.sheasy.auth.EmailCodeLimitsTest.retryAfter;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.auth.email.EmailMessage;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.logging.PiiMasker;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import io.micrometer.core.instrument.Counter;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.connection.DataType;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.request.MockMvcRequestBuilders;

/** AUTH-03: change of the account email, steps 1–3 + confirm (specs/tasks/R1/AUTH-03-change-email.md). */
@ExtendWith(OutputCaptureExtension.class)
class EmailChangeTest extends AuthIntegrationTest {

    static final String IP = "203.0.130.1";

    @Autowired
    SessionService sessions;

    @Autowired
    AuthMetrics metrics;

    @Autowired
    PiiHasher hasher;

    @Autowired
    AuthRateLimitService rateLimits;

    @Autowired
    EmailChangeService emailChanges;

    // ── validation ──

    @Test
    void invalidNewEmailAndSameAsCurrentAreValidationErrors() throws Exception {
        String old = "aynur" + UUID.randomUUID().toString().substring(0, 8) + "@gmail.com";
        UUID user = createUserWithEmail(old);
        String token = sessions.issue(user).accessToken();

        JsonNode bad = assertError(change(token, "bad@"), 400, "VALIDATION_ERROR");
        assertThat(bad.path("details").path("fields").get(0).path("field").asText()).isEqualTo("newEmail");

        JsonNode same = assertError(change(token, old.toUpperCase()), 400, "VALIDATION_ERROR");
        assertThat(same.path("details").path("fields").get(0).path("field").asText()).isEqualTo("newEmail");
        assertThat(same.path("details").path("fields").get(0).path("code").asText()).isEqualTo("same_as_current");
        assertThat(stub().messages()).isEmpty();
    }

    @Test
    void confirmWithoutRefreshTokenOrWithShortCodeIsValidationError() throws Exception {
        String token = sessions.issue(createUserWithEmail(newEmail())).accessToken();
        String id = UUID.randomUUID().toString();

        assertError(post("/v1/me/email/confirm", token, "{\"challengeId\":\"" + id + "\",\"code\":\"123456\"}"), 400,
                "VALIDATION_ERROR");
        assertError(post("/v1/me/email/confirm", token,
                "{\"challengeId\":\"" + id + "\",\"code\":\"12345\",\"refreshToken\":\"x\"}"), 400, "VALIDATION_ERROR");
        assertError(post("/v1/me/email/verify-current", token, "{\"challengeId\":\"" + id + "\",\"code\":\"12345\"}"), 400,
                "VALIDATION_ERROR");
        assertError(post("/v1/me/email/resend-new", token, "{}"), 400, "VALIDATION_ERROR");
    }

    // ── core logic ──

    @Test
    void threeStepsChangeTheEmailAndNoticeGoesToTheOldAddress() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        UUID device = addDevice(user);

        String c1 = step1(a.accessToken(), fresh);
        List<EmailMessage> toOld = stub().messagesTo(old);
        assertThat(toOld).hasSize(1);
        assertThat(toOld.get(0).tag()).isEqualTo("email_change_current");
        assertThat(CODE.matcher(toOld.get(0).textBody()).find()).isTrue();
        assertThat(toOld.get(0).textBody()).contains(PiiMasker.maskEmail(fresh)).doesNotContain(fresh);
        assertThat(stub().messagesTo(fresh)).isEmpty();

        String c2 = step2(a.accessToken(), c1, lastCode(old));
        assertThat(c2).isNotEqualTo(c1);
        List<EmailMessage> toNew = stub().messagesTo(fresh);
        assertThat(toNew).hasSize(1);
        assertThat(toNew.get(0).tag()).isEqualTo("email_change_new");
        assertThat(toNew.get(0).textBody()).contains("Əgər bu siz deyilsinizsə");

        clock.advance(Duration.ofSeconds(2));
        MvcResult done = confirm(a.accessToken(), c2, lastCode(fresh), a.refreshToken(), device);
        assertThat(done.getResponse().getStatus()).as(body(done)).isEqualTo(200);
        JsonNode response = SpecSchemaContract.assertConforms("EmailChangeConfirmResponse", body(done));
        assertThat(response.path("me").path("email").asText()).isEqualTo(fresh);
        assertThat(response.path("tokens").path("refreshToken").asText()).isNotEqualTo(a.refreshToken());
        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(fresh);

        List<EmailMessage> notices = stub().messagesTo(old).stream().filter(m -> m.tag().equals("email_changed")).toList();
        assertThat(notices).hasSize(1);
        assertThat(notices.get(0).textBody()).contains(PiiMasker.maskEmail(fresh)).doesNotContain(fresh)
                .contains("support@sheasy.az");
    }

    @Test
    void otherSessionsAndDevicesEndAndTheCallerGetsANewWorkingSession() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        SessionService.Tokens c = sessions.issue(user);
        UUID deviceA = addDevice(user);
        addDevice(user);
        addDevice(user);

        String c2 = step2(a.accessToken(), step1(a.accessToken(), fresh), lastCode(old));
        clock.advance(Duration.ofSeconds(2));
        MvcResult done = confirm(a.accessToken(), c2, lastCode(fresh), a.refreshToken(), deviceA);
        assertThat(done.getResponse().getStatus()).as(body(done)).isEqualTo(200);
        JsonNode tokens = json(done).path("tokens");

        assertError(refresh(b.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertError(refresh(c.refreshToken()), 401, "INVALID_REFRESH_TOKEN");
        assertError(me(b.accessToken()), 401, "UNAUTHORIZED");
        assertError(me(a.accessToken()), 401, "UNAUTHORIZED");
        assertError(refresh(a.refreshToken()), 401, "INVALID_REFRESH_TOKEN"); // D-84: the old family is gone
        assertThat(me(tokens.path("accessToken").asText()).getResponse().getStatus()).isEqualTo(200);
        assertThat(refresh(tokens.path("refreshToken").asText()).getResponse().getStatus()).isEqualTo(200);
        assertThat(jdbc.queryForList("SELECT id FROM devices WHERE user_id = ?", UUID.class, user)).containsExactly(deviceA);
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(1);
    }

    @Test
    void foreignOrMissingDeviceIdDeletesAllDevicesOfTheCallerOnly() throws Exception {
        UUID user = createUserWithEmail(newEmail());
        UUID other = createUserWithEmail(newEmail());
        UUID foreign = addDevice(other);
        addDevice(user);
        SessionService.Tokens a = sessions.issue(user);

        changeEmail(user, a, newEmail(), foreign);

        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user)).isZero();
        assertThat(jdbc.queryForList("SELECT id FROM devices WHERE user_id = ?", UUID.class, other)).containsExactly(foreign);
    }

    @Test
    void afterTheChangeSignInWorksWithTheNewAddressOnly() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        changeEmail(user, sessions.issue(user), fresh, null);

        JsonNode withNew = signIn(fresh, "203.0.130.10");
        assertThat(withNew.path("isNewUser").asBoolean()).isFalse();
        assertThat(userIdByEmail(fresh)).isEqualTo(user);
        JsonNode withOld = signIn(old, "203.0.130.11");
        assertThat(withOld.path("isNewUser").asBoolean()).isTrue();
        assertThat(userIdByEmail(old)).isNotEqualTo(user);
    }

    @Test
    void relayFlagIsRecomputedAndLinkedIdentitiesStay() throws Exception {
        String relay = "x" + UUID.randomUUID().toString().substring(0, 8) + "@privaterelay.appleid.com";
        UUID user = createUserWithEmail(relay);
        jdbc.update("UPDATE users SET email_is_private_relay = true WHERE id = ?", user);
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), user, "sub-" + UUID.randomUUID());
        String real = newEmail();

        JsonNode me = changeEmail(user, sessions.issue(user), real, null).path("me");

        assertThat(me.path("emailIsPrivateRelay").asBoolean()).isFalse();
        assertThat(me.path("signInMethods").toString()).contains("google");
        assertThat(jdbc.queryForObject("SELECT email_is_private_relay FROM users WHERE id = ?", Boolean.class, user)).isFalse();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM auth_identities WHERE user_id = ?", Integer.class, user)).isEqualTo(1);

        String relayAgain = "y" + UUID.randomUUID().toString().substring(0, 8) + "@privaterelay.appleid.com";
        clock.advance(Duration.ofSeconds(2));
        JsonNode back = changeEmail(user, sessions.issue(user), relayAgain, null).path("me");
        assertThat(back.path("emailIsPrivateRelay").asBoolean()).isTrue();
    }

    @Test
    void repeatingStepOneAfter61SecondsReplacesTheFirstCode() throws Exception {
        String old = newEmail();
        String token = sessions.issue(createUserWithEmail(old)).accessToken();
        String fresh = newEmail();
        String first = step1(token, fresh);
        String firstCode = lastCode(old);
        assertRateLimited(change(token, fresh), "OTP_RESEND_TOO_EARLY");
        clock.advance(Duration.ofSeconds(61));
        String second = step1(token, fresh);

        assertError(verifyCurrent(token, first, firstCode), 400, "OTP_EXPIRED");
        assertThat(step2(token, second, lastCode(old))).isNotEmpty();
    }

    @Test
    void resendNewAfter61SecondsReplacesTheStepTwoChallenge() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        String c2 = step2(a.accessToken(), step1(a.accessToken(), fresh), lastCode(old));
        String firstNewCode = lastCode(fresh);
        assertRateLimited(post("/v1/me/email/resend-new", a.accessToken(), "{\"challengeId\":\"" + c2 + "\"}"),
                "OTP_RESEND_TOO_EARLY");
        clock.advance(Duration.ofSeconds(61));

        MvcResult resent = post("/v1/me/email/resend-new", a.accessToken(), "{\"challengeId\":\"" + c2 + "\"}");
        assertThat(resent.getResponse().getStatus()).as(body(resent)).isEqualTo(202);
        String c3 = SpecSchemaContract.assertConforms("OtpChallengeResponse", body(resent)).path("challengeId").asText();
        assertThat(c3).isNotEqualTo(c2);
        assertThat(stub().messagesTo(fresh)).hasSize(2);

        clock.advance(Duration.ofSeconds(2));
        assertError(confirm(a.accessToken(), c2, firstNewCode, a.refreshToken(), null), 400, "OTP_EXPIRED");
        MvcResult done = confirm(a.accessToken(), c3, lastCode(fresh), a.refreshToken(), null);
        assertThat(done.getResponse().getStatus()).as(body(done)).isEqualTo(200);
    }

    // ── error handling ──

    @Test
    void addressOfAnotherUserIsEmailTakenAndNothingIsSent() throws Exception {
        String taken = newEmail();
        createUserWithEmail(taken);
        String token = sessions.issue(createUserWithEmail(newEmail())).accessToken();

        assertError(change(token, taken), 409, "EMAIL_TAKEN");

        assertThat(stub().messages()).isEmpty();
    }

    @Test
    void addressTakenBetweenStepOneAndTwoKeepsTheStepOneChallenge() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        String token = sessions.issue(createUserWithEmail(old)).accessToken();
        String c1 = step1(token, fresh);
        String code = lastCode(old);
        UUID rival = createUserWithEmail(fresh);

        assertError(verifyCurrent(token, c1, code), 409, "EMAIL_TAKEN");
        assertThat(stub().messagesTo(fresh)).isEmpty();

        jdbc.update("UPDATE users SET email = ? WHERE id = ?", newEmail(), rival); // the address is free again
        assertThat(step2(token, c1, code)).isNotEmpty();
    }

    @Test
    void addressTakenBetweenStepTwoAndConfirmChangesNothingAndRevokesNothing() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens b = sessions.issue(user);
        UUID device = addDevice(user);
        String c2 = step2(a.accessToken(), step1(a.accessToken(), fresh), lastCode(old));
        createUserWithEmail(fresh);
        clock.advance(Duration.ofSeconds(2));

        assertError(confirm(a.accessToken(), c2, lastCode(fresh), a.refreshToken(), null), 409, "EMAIL_TAKEN");

        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(old);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM devices WHERE id = ?", Integer.class, device)).isEqualTo(1);
        assertThat(me(a.accessToken()).getResponse().getStatus()).isEqualTo(200);
        assertThat(refresh(b.refreshToken()).getResponse().getStatus()).isEqualTo(200);
    }

    /** SUP-T7: the change is logged with HMACs only, in the same transaction; SUP-T8: deletion is locked afterwards. */
    @Test
    void changeIsLoggedWithHashesOnlyAndLocksDeletion() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);

        JsonNode done = changeEmail(user, a, fresh, null);

        List<Map<String, Object>> rows = jdbc.queryForList("SELECT * FROM email_change_log WHERE user_id = ?", user);
        assertThat(rows).hasSize(1);
        assertThat(rows.get(0)).containsEntry("old_email_hash", hasher.hash(old)).containsEntry("new_email_hash", hasher.hash(fresh));
        assertThat(rows.get(0).get("changed_at")).isEqualTo(
                jdbc.queryForObject("SELECT tokens_valid_after FROM users WHERE id = ?", Object.class, user));
        assertThat(rows.get(0).values().toString()).doesNotContain(old).doesNotContain(fresh);

        String token = done.path("tokens").path("accessToken").asText();
        JsonNode locked = assertError(post("/v1/me/deletion-code", token, "{\"locale\":\"az\"}"), 409,
                "DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        assertThat(locked.path("details").path("lockedUntil").asText()).isNotBlank();
    }

    @Test
    void failedConfirmLogsNothing() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        String c2 = step2(a.accessToken(), step1(a.accessToken(), fresh), lastCode(old));
        createUserWithEmail(fresh);
        clock.advance(Duration.ofSeconds(2));

        assertError(confirm(a.accessToken(), c2, lastCode(fresh), a.refreshToken(), null), 409, "EMAIL_TAKEN");

        assertThat(jdbc.queryForObject("SELECT count(*) FROM email_change_log WHERE user_id = ?", Integer.class, user)).isZero();
    }

    /**
     * Leyla L-1: a support change-email that commits while confirm waits for the user row (after its first session
     * check) wins; the caller's family is now older than tokens_valid_after, so it gets 401 and no new family.
     */
    @Test
    void supportChangeCommittedBetweenSessionCheckAndApplyWins() throws Exception {
        String old = newEmail();
        String thief = newEmail();
        String restored = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        String c2 = step2(a.accessToken(), step1(a.accessToken(), thief), lastCode(old));
        String code = lastCode(thief);
        clock.advance(Duration.ofSeconds(2));

        CompletableFuture<MvcResult> confirm = new CompletableFuture<>();
        holdingUserRow(user, () -> emailChanges.applyBySupport(user, restored), () -> {
            // Support's change is not committed yet: confirm passes its first check and waits for the row lock.
            CompletableFuture.runAsync(() -> {
                try {
                    confirm.complete(confirm(a.accessToken(), c2, code, a.refreshToken(), null));
                } catch (Throwable e) {
                    confirm.completeExceptionally(e);
                }
            });
            awaitLockWaiter(jdbc);
        });

        assertError(confirm.get(10, TimeUnit.SECONDS), 401, "INVALID_REFRESH_TOKEN");
        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(restored);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM email_change_log WHERE user_id = ?", Integer.class, user))
                .isEqualTo(1);
    }

    @Test
    void stepTwoDuringTheNewAddressCooldownOrOverItsHourlyLimitKeepsTheStepOneCode() throws Exception {
        String fresh = newEmail();
        // Another master has just got a code at this address: cooldown 60 s for email_change_new + address.
        String oldA = newEmail();
        String tokenA = sessions.issue(createUserWithEmail(oldA)).accessToken();
        step2(tokenA, step1(tokenA, fresh), lastCode(oldA));

        String oldB = newEmail();
        String tokenB = sessions.issue(createUserWithEmail(oldB)).accessToken();
        String c1 = step1(tokenB, fresh);
        String code = lastCode(oldB);
        assertRateLimited(verifyCurrent(tokenB, c1, code), "OTP_RESEND_TOO_EARLY");

        clock.advance(Duration.ofSeconds(61));
        String address = "otp:mail:h:" + hasher.hash(fresh);
        for (int i = 0; i < 5; i++) {
            rateLimits.record(address, Duration.ofHours(1));
        }
        assertRateLimited(verifyCurrent(tokenB, c1, code), "OTP_SEND_LIMIT");

        redis.delete(address); // the hour is over
        assertThat(step2(tokenB, c1, code)).isNotEmpty();
    }

    @Test
    void providerFailureInStepTwoIsServiceUnavailableAndTheSameCodeWorksAgain() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        String token = sessions.issue(createUserWithEmail(old)).accessToken();
        String c1 = step1(token, fresh);
        String code = lastCode(old);

        stub().setFailing(true);
        assertError(verifyCurrent(token, c1, code), 503, "EMAIL_SEND_FAILED");
        stub().setFailing(false);

        String c2 = step2(token, c1, code);
        assertThat(c2).isNotEqualTo(c1);
        assertThat(stub().messagesTo(fresh)).hasSize(1);
    }

    @Test
    void threeWrongCodesInStepTwoLockTheCurrentAddress() throws Exception {
        String old = newEmail();
        String token = sessions.issue(createUserWithEmail(old)).accessToken();
        String c1 = step1(token, newEmail());
        String wrong = wrong(lastCode(old));

        assertThat(assertError(verifyCurrent(token, c1, wrong), 400, "OTP_INVALID").path("details").path("attemptsLeft").asInt())
                .isEqualTo(2);
        assertThat(assertError(verifyCurrent(token, c1, wrong), 400, "OTP_INVALID").path("details").path("attemptsLeft").asInt())
                .isEqualTo(1);
        MvcResult locked = verifyCurrent(token, c1, wrong);
        assertRateLimited(locked, "OTP_ATTEMPTS_EXCEEDED");
        assertThat(retryAfter(locked)).isEqualTo(600);
        assertRateLimited(change(token, newEmail()), "OTP_ATTEMPTS_EXCEEDED");
    }

    @Test
    void wrongKindOfChallengeIsExpired() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        String c1 = step1(a.accessToken(), fresh);
        String codeOld = lastCode(old);
        // A step-1 challenge, a sign_in challenge and a challenge of another user are no use in confirm.
        assertError(confirm(a.accessToken(), c1, codeOld, a.refreshToken(), null), 400, "OTP_EXPIRED");
        String signInChallenge = startOk(newEmail(), "203.0.130.20");
        assertError(confirm(a.accessToken(), signInChallenge, "123456", a.refreshToken(), null), 400, "OTP_EXPIRED");
        String c2 = step2(a.accessToken(), c1, codeOld);
        UUID other = createUserWithEmail(newEmail());
        SessionService.Tokens o = sessions.issue(other);
        assertError(confirm(o.accessToken(), c2, lastCode(fresh), o.refreshToken(), null), 400, "OTP_EXPIRED");
        // An email_change_new challenge is no use in step 2 or as the current-address step.
        assertError(verifyCurrent(a.accessToken(), c2, lastCode(fresh)), 400, "OTP_EXPIRED");
        assertError(post("/v1/me/email/resend-new", a.accessToken(), "{\"challengeId\":\"" + c1 + "\"}"), 400, "OTP_EXPIRED");
        assertError(verifyCurrent(o.accessToken(), UUID.randomUUID().toString(), "123456"), 400, "OTP_EXPIRED");
    }

    @Test
    void badRefreshTokenIsUnauthorizedAndTheChallengeIsNotConsumed() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        SessionService.Tokens stranger = sessions.issue(createUserWithEmail(newEmail()));
        String c2 = step2(a.accessToken(), step1(a.accessToken(), fresh), lastCode(old));
        String code = lastCode(fresh);
        clock.advance(Duration.ofSeconds(2));

        // rotated, then superseded (two rotations inside the grace), unknown, another user's
        String rotated = a.refreshToken();
        String first = json(refresh(rotated)).path("refreshToken").asText();
        String second = json(refresh(rotated)).path("refreshToken").asText();
        for (String token : new String[] {rotated, first, "unknown-" + UUID.randomUUID(), stranger.refreshToken()}) {
            assertError(confirm(a.accessToken(), c2, code, token, null), 401, "INVALID_REFRESH_TOKEN");
        }
        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(old);

        MvcResult done = confirm(a.accessToken(), c2, code, second, null);
        assertThat(done.getResponse().getStatus()).as(body(done)).isEqualTo(200);
    }

    @Test
    void sixthStepOneRequestInADayIsSendLimit() throws Exception {
        String token = sessions.issue(createUserWithEmail(newEmail())).accessToken();
        String fresh = newEmail();
        for (int i = 0; i < 5; i++) {
            step1(token, fresh);
            clock.advance(Duration.ofSeconds(61));
        }
        Counter counter = metrics.registry().find(AuthMetrics.RATE_LIMITED).tag("reason", "user_daily").counter();
        double before = counter == null ? 0 : counter.count();

        assertRateLimited(change(token, fresh), "OTP_SEND_LIMIT");

        assertThat(metrics.registry().find(AuthMetrics.RATE_LIMITED).tag("reason", "user_daily").counter().count())
                .isEqualTo(before + 1);
    }

    @Test
    void failedNoticeToTheOldAddressDoesNotFailTheChange(CapturedOutput output) throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        String c2 = step2(a.accessToken(), step1(a.accessToken(), fresh), lastCode(old));
        String code = lastCode(fresh);
        clock.advance(Duration.ofSeconds(2));

        stub().setFailing(true);
        MvcResult done = confirm(a.accessToken(), c2, code, a.refreshToken(), null);

        assertThat(done.getResponse().getStatus()).as(body(done)).isEqualTo(200);
        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(fresh);
        assertThat(output.getOut()).contains("email_changed_notice_failed userId=" + user);
    }

    @Test
    void allFourEndpointsRequireBearer() throws Exception {
        String id = UUID.randomUUID().toString();
        assertError(post("/v1/me/email/change", null, "{\"newEmail\":\"a@gmail.com\",\"locale\":\"az\"}"), 401, "UNAUTHORIZED");
        assertError(post("/v1/me/email/verify-current", null, "{\"challengeId\":\"" + id + "\",\"code\":\"123456\"}"), 401,
                "UNAUTHORIZED");
        assertError(post("/v1/me/email/resend-new", null, "{\"challengeId\":\"" + id + "\"}"), 401, "UNAUTHORIZED");
        assertError(post("/v1/me/email/confirm", null,
                "{\"challengeId\":\"" + id + "\",\"code\":\"123456\",\"refreshToken\":\"x\"}"), 401, "UNAUTHORIZED");
    }

    // ── security ──

    @Test
    void sessionAloneCannotChangeTheEmail() throws Exception {
        String old = newEmail();
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);

        // No step-1 code was ever verified: any challenge id (fabricated or the unverified step-1 one) is rejected.
        assertError(confirm(a.accessToken(), UUID.randomUUID().toString(), "123456", a.refreshToken(), null), 400, "OTP_EXPIRED");
        String c1 = step1(a.accessToken(), newEmail());
        assertError(confirm(a.accessToken(), c1, lastCode(old), a.refreshToken(), null), 400, "OTP_EXPIRED");

        assertThat(jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user)).isEqualTo(old);
    }

    @Test
    void logsAndRedisHoldNoAddressCodeOrRefreshToken(CapturedOutput output) throws Exception {
        String old = "aynur." + UUID.randomUUID().toString().substring(0, 8) + "@gmail.com";
        String fresh = "leyla." + UUID.randomUUID().toString().substring(0, 8) + "@gmail.com";
        UUID user = createUserWithEmail(old);
        SessionService.Tokens a = sessions.issue(user);
        String c1 = step1(a.accessToken(), fresh);
        String codeOld = lastCode(old);
        String midway = dumpRedis();
        assertThat(midway).contains(fresh); // data-models §14: plain text for ≤ 600 s
        String c2 = step2(a.accessToken(), c1, codeOld);
        String codeNew = lastCode(fresh);
        assertThat(dumpRedis()).doesNotContain(old);
        clock.advance(Duration.ofSeconds(2));
        MvcResult done = confirm(a.accessToken(), c2, codeNew, a.refreshToken(), null);
        assertThat(done.getResponse().getStatus()).isEqualTo(200);

        assertThat(dumpRedis()).doesNotContain(fresh).doesNotContain(old).doesNotContain("leyla.").doesNotContain("aynur.");
        String logs = output.getAll();
        assertThat(logs).doesNotContain(fresh).doesNotContain(old).doesNotContain("leyla.").doesNotContain("aynur.")
                .doesNotContain(a.refreshToken()).doesNotContain(json(done).path("tokens").path("refreshToken").asText())
                .contains("email_changed userId=" + user);
        for (String code : new String[] {codeOld, codeNew}) {
            assertThat(Pattern.compile("(?<![0-9])" + code + "(?![0-9])").matcher(logs).find()).as("code in logs").isFalse();
        }
    }

    @Test
    void redisHoldsNoNewEmailAfterBothChallengesExpired() throws Exception {
        String old = newEmail();
        String fresh = newEmail();
        String token = sessions.issue(createUserWithEmail(old)).accessToken();
        step2(token, step1(token, fresh), lastCode(old));
        clock.advance(Duration.ofSeconds(61));
        step1(token, fresh); // a second step-1 challenge, too
        assertThat(dumpRedis()).contains(fresh);

        for (String key : redis.keys("otp:ch:*")) {
            redis.expire(key, Duration.ofMillis(1));
        }
        Thread.sleep(100);

        assertThat(dumpRedis()).doesNotContain(fresh);
    }

    // ── helpers ──

    /** The whole flow for a user whose current email is {@code users.email}; returns the confirm response. */
    JsonNode changeEmail(UUID user, SessionService.Tokens caller, String newEmail, UUID deviceId) throws Exception {
        String old = jdbc.queryForObject("SELECT email FROM users WHERE id = ?", String.class, user);
        String c2 = step2(caller.accessToken(), step1(caller.accessToken(), newEmail), lastCode(old));
        clock.advance(Duration.ofSeconds(2));
        MvcResult done = confirm(caller.accessToken(), c2, lastCode(newEmail), caller.refreshToken(), deviceId);
        assertThat(done.getResponse().getStatus()).as(body(done)).isEqualTo(200);
        return SpecSchemaContract.assertConforms("EmailChangeConfirmResponse", body(done));
    }

    String step1(String token, String newEmail) throws Exception {
        MvcResult result = change(token, newEmail);
        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(202);
        return SpecSchemaContract.assertConforms("OtpChallengeResponse", body(result)).path("challengeId").asText();
    }

    String step2(String token, String challengeId, String code) throws Exception {
        MvcResult result = verifyCurrent(token, challengeId, code);
        assertThat(result.getResponse().getStatus()).as(body(result)).isEqualTo(202);
        return SpecSchemaContract.assertConforms("OtpChallengeResponse", body(result)).path("challengeId").asText();
    }

    MvcResult change(String token, String newEmail) throws Exception {
        return post("/v1/me/email/change", token, "{\"newEmail\":\"" + newEmail + "\",\"locale\":\"az\"}");
    }

    MvcResult verifyCurrent(String token, String challengeId, String code) throws Exception {
        return post("/v1/me/email/verify-current", token, "{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code + "\"}");
    }

    MvcResult confirm(String token, String challengeId, String code, String refreshToken, UUID deviceId) throws Exception {
        return post("/v1/me/email/confirm", token, "{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code
                + "\",\"refreshToken\":\"" + refreshToken + "\"" + (deviceId == null ? "" : ",\"deviceId\":\"" + deviceId + "\"")
                + "}");
    }

    MvcResult post(String path, String token, String content) throws Exception {
        MockHttpServletRequestBuilder request = MockMvcRequestBuilders.post(path).contentType(MediaType.APPLICATION_JSON)
                .content(content);
        if (token != null) {
            request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        }
        return mvc.perform(request.with(r -> {
            r.setRemoteAddr(IP);
            return r;
        })).andReturn();
    }

    MvcResult me(String token) throws Exception {
        return mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
    }

    MvcResult refresh(String refreshToken) throws Exception {
        return mvc.perform(MockMvcRequestBuilders.post("/v1/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}")).andReturn();
    }

    UUID addDevice(UUID user) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", id, user,
                "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
        return id;
    }

    String dumpRedis() {
        StringBuilder dump = new StringBuilder();
        Set<String> keys = redis.keys("*");
        for (String key : keys == null ? Set.<String>of() : keys) {
            dump.append(key).append('=');
            DataType type = redis.type(key);
            if (type == DataType.STRING) {
                dump.append(redis.opsForValue().get(key));
            } else if (type == DataType.HASH) {
                dump.append(redis.opsForHash().entries(key));
            } else {
                dump.append(type);
            }
            dump.append('\n');
        }
        return dump.toString();
    }
}
