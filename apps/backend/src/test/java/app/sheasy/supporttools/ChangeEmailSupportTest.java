package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.SessionService;
import app.sheasy.auth.email.EmailMessage;
import app.sheasy.auth.email.EmailSender;
import app.sheasy.auth.email.StubEmailSender;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.logging.PiiMasker;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;

/** SUP-T3 {@code change-email} (specs/support-tools.md §3.3), AC T3-V1…T3-V4, T3-C1…T3-C9, T3-S1. */
class ChangeEmailSupportTest extends SupportPortTestBase {

    private static final Pattern CODE = Pattern.compile("(?<![0-9])[0-9]{6}(?![0-9])");
    private static final String TERMS = "2026-12-01";

    @Autowired
    SessionService sessions;

    @Autowired
    EmailSender emailSender;

    @Autowired
    PiiHasher hasher;

    @org.springframework.beans.factory.annotation.Value("${sheasy.hmac-secret}")
    String hmacSecret;

    StubEmailSender stub() {
        return (StubEmailSender) emailSender;
    }

    @BeforeEach
    void clearMail() {
        stub().setFailing(false);
    }

    @AfterEach
    void restore() {
        stub().setFailing(false);
        swapSessionRedis(redis);
    }

    private void swapSessionRedis(StringRedisTemplate template) {
        Object target = AopTestUtils.getTargetObject(sessions); // Object: otherwise javac picks setField(Class, ...)
        ReflectionTestUtils.setField(target, "redis", template);
    }

    static String path(UUID user) {
        return "/internal/support/v1/accounts/" + user + "/change-email";
    }

    static String body(String newEmail, boolean confirm) {
        return "{\"newEmail\":\"" + newEmail + "\",\"confirm\":" + confirm + "}";
    }

    static String freshEmail() {
        return "s" + UUID.randomUUID().toString().replace("-", "").substring(0, 12) + "@support-test.az";
    }

    private Map<String, Object> userRow(UUID user) {
        return jdbc.queryForMap("SELECT email, email_verified_at, email_is_private_relay, tokens_valid_after, updated_at "
                + "FROM users WHERE id = ?", user);
    }

    private int logRows(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM email_change_log WHERE user_id = ?", Integer.class, user);
    }

    private int devices(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, user);
    }

    private List<String> outcomes(UUID user) {
        return jdbc.queryForList("SELECT outcome FROM support_actions WHERE user_id = ? ORDER BY at", String.class, user);
    }

    private List<EmailMessage> mailTo(String address) {
        return stub().messagesTo(address);
    }

    // ── validation ──

    /** T3-V1. */
    @ParameterizedTest
    @ValueSource(strings = {"bad@", "a b@example.az", "ayna@example", "ünvan@example.az"})
    void invalidNewEmailIsValidationErrorWithoutAudit(String newEmail) {
        UUID user = createUser();

        Http response = support(path(user), body(newEmail, true));

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        assertThat(response.fields()).containsExactly(Map.entry("newEmail", "invalid"));
        assertThat(response.body()).doesNotContain(newEmail);
        assertThat(userRow(user).get("email")).isEqualTo(email(user));
        assertThat(auditRows(user)).isZero();
    }

    /** T3-V1: longer than 254 characters. */
    @Test
    void newEmailLongerThan254IsInvalid() {
        UUID user = createUser();
        String tooLong = "a".repeat(60) + "@" + "b".repeat(63) + "." + "c".repeat(63) + "." + "d".repeat(63) + ".az";
        assertThat(tooLong.length()).isGreaterThan(254);

        Http response = support(path(user), body(tooLong, false));

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("newEmail", "invalid"));
    }

    /** T3-V1 (QA): an empty or blank string is present, so it is {@code invalid}, not {@code required} (§3.3 rule 1). */
    @org.junit.jupiter.api.Disabled("QA defect SUP-T3 D-1: blank newEmail answers code=required; enable with the fix")
    @ParameterizedTest
    @ValueSource(strings = {"", "   "})
    void blankNewEmailIsInvalidNotRequired(String newEmail) {
        UUID user = createUser();

        Http response = support(path(user), body(newEmail, false));

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("newEmail", "invalid"));
        assertThat(auditRows(user)).isZero();
    }

    /** T3-V1 (QA): {@code "newEmail": null} is {@code required}, like a missing key. */
    @Test
    void nullNewEmailIsRequired() {
        UUID user = createUser();

        Http response = support(path(user), "{\"newEmail\":null,\"confirm\":false}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("newEmail", "required"));
    }

    /** T3-S1 (QA): neither the HMAC secret nor an address reaches the log of a preview and a confirm. */
    @Test
    void hmacSecretIsNeverLogged(CapturedOutput output) {
        UUID user = createUser();
        String newEmail = freshEmail();

        assertThat(support(path(user), body(newEmail, false)).status()).isEqualTo(200);
        assertThat(support(path(user), body(newEmail, true)).status()).isEqualTo(200);

        assertThat(hmacSecret).isNotBlank();
        assertThat(output.getOut() + output.getErr()).doesNotContain(hmacSecret).doesNotContain(newEmail)
                .doesNotContain(email(user));
    }

    @Test
    void missingNewEmailIsRequired() {
        UUID user = createUser();

        Http response = support(path(user), "{\"confirm\":true}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("newEmail", "required"));
        assertThat(auditRows(user)).isZero();
    }

    /** T3-V2: after trim and lower case. */
    @Test
    void sameAsCurrentIsValidationErrorAndAudited() {
        UUID user = createUser();

        Http response = support(path(user), body("  " + email(user).toUpperCase() + " ", true));

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("newEmail", "same_as_current"));
        assertThat(outcomes(user)).containsExactly("VALIDATION_ERROR");
        assertThat(logRows(user)).isZero();
    }

    /** T3-V3. */
    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void emailOfAnotherUserIsTakenInPreviewAndConfirm(boolean confirm) {
        UUID user = createUser();
        UUID other = createUser();
        addDevice(user);
        Map<String, Object> before = userRow(user);

        Http response = support(path(user), body(email(other), confirm));

        assertThat(response.status()).isEqualTo(409);
        assertThat(response.code()).isEqualTo("EMAIL_TAKEN");
        assertThat(userRow(user)).isEqualTo(before);
        assertThat(devices(user)).isEqualTo(1);
        assertThat(logRows(user)).isZero();
        assertThat(mailTo(email(user))).isEmpty();
        assertThat(mailTo(email(other))).isEmpty();
        assertThat(outcomes(user)).containsExactly("EMAIL_TAKEN");
    }

    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void unknownUserIsNotFoundAndAudited(boolean confirm) {
        UUID unknown = UUID.randomUUID();

        Http response = support(path(unknown), body(freshEmail(), confirm));

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        assertThat(outcomes(unknown)).containsExactly("NOT_FOUND");
    }

    // ── preview ──

    /** T3-C1, T3-V4. */
    @Test
    void previewShowsTheNewEmailInFullOnlyInTheResponseAndChangesNothing(CapturedOutput output) {
        UUID user = createUser();
        sessions.issue(user);
        addDevice(user);
        addDevice(user);
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), user, "g-" + user);
        Map<String, Object> before = userRow(user);
        String newEmail = freshEmail();
        int logFrom = output.getOut().length();

        Http response = support(path(user), body(" " + newEmail.toUpperCase() + " ", false));

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("userId").asText()).isEqualTo(user.toString());
        assertThat(response.json().path("preview").asBoolean()).isTrue();
        assertThat(response.json().path("currentEmailMasked").asText()).isEqualTo(PiiMasker.maskEmail(email(user)));
        assertThat(response.json().path("newEmail").asText()).isEqualTo(newEmail);
        assertThat(response.json().path("newEmailIsPrivateRelay").asBoolean()).isFalse();
        assertThat(response.json().path("devices").asInt()).isEqualTo(2);
        assertThat(response.json().path("activeFamilies").asInt()).isEqualTo(1);
        assertThat(response.json().path("linkedProviders").toString()).isEqualTo("[\"google\"]");
        assertThat(response.body()).doesNotContain(email(user));

        assertThat(userRow(user)).isEqualTo(before);
        assertThat(logRows(user)).isZero();
        assertThat(devices(user)).isEqualTo(2);
        assertThat(redis.opsForZSet().zCard("rt:user:" + user)).isEqualTo(1);
        assertThat(mailTo(email(user))).isEmpty();
        assertThat(mailTo(newEmail)).isEmpty();
        assertThat(outcomes(user)).containsExactly("preview");

        String logs = output.getOut().substring(logFrom);
        assertThat(logs).contains("support_action action=change_email actor=tural ticket=2027-001 userId=" + user
                + " outcome=preview");
        assertThat(logs).doesNotContainIgnoringCase(newEmail).doesNotContain(PiiMasker.maskEmail(newEmail))
                .doesNotContain("support-test.az");
        assertThat(jdbc.queryForMap("SELECT * FROM support_actions WHERE user_id = ?", user).values().toString())
                .doesNotContain(newEmail).doesNotContain("support-test.az").doesNotContain(email(user));
    }

    // ── execute ──

    /** T3-C2, T3-C5 (az), T3-S1. */
    @Test
    void confirmChangesEverythingInOneTransactionAndNotifiesBothAddresses(CapturedOutput output) {
        UUID user = createUser();
        String old = email(user);
        sessions.issue(user);
        sessions.issue(user);
        addDevice(user);
        addDevice(user);
        clock.advance(Duration.ofSeconds(2));
        String newEmail = freshEmail();

        Http response = support(path(user), body(newEmail, true));

        assertThat(response.status()).isEqualTo(200);
        Instant changedAt = Instant.parse(response.json().path("changedAt").asText());
        assertThat(response.json().path("preview").asBoolean()).isFalse();
        assertThat(response.json().path("emailMasked").asText()).isEqualTo(PiiMasker.maskEmail(newEmail));
        assertThat(response.json().path("changedAt").asText()).endsWith("Z");
        assertThat(response.json().path("devicesDeleted").asInt()).isEqualTo(2);
        assertThat(response.json().path("familiesRevoked").asInt()).isEqualTo(2);
        assertThat(response.json().path("redisCleanup").asText()).isEqualTo("ok");
        assertThat(response.json().path("noticeOld").asText()).isEqualTo("sent");
        assertThat(response.json().path("noticeNew").asText()).isEqualTo("sent");
        assertThat(Instant.parse(response.json().path("deletionLockedUntil").asText()))
                .isEqualTo(changedAt.plus(Duration.ofDays(7)));
        assertThat(response.body()).doesNotContain(newEmail).doesNotContain(old);

        Map<String, Object> row = userRow(user);
        assertThat(row.get("email")).isEqualTo(newEmail);
        assertThat(row.get("email_is_private_relay")).isEqualTo(false);
        assertThat(((Timestamp) row.get("email_verified_at")).toInstant()).isEqualTo(changedAt);
        assertThat(((Timestamp) row.get("tokens_valid_after")).toInstant()).isEqualTo(changedAt);
        assertThat(((Timestamp) row.get("updated_at")).toInstant()).isEqualTo(changedAt);
        Map<String, Object> log = jdbc.queryForMap("SELECT changed_at, old_email_hash, new_email_hash FROM email_change_log "
                + "WHERE user_id = ?", user);
        assertThat(log.get("old_email_hash")).isEqualTo(hasher.hashEmail(old));
        assertThat(log.get("new_email_hash")).isEqualTo(hasher.hashEmail(newEmail));
        assertThat(((Timestamp) log.get("changed_at")).toInstant()).isEqualTo(changedAt);
        assertThat(devices(user)).isZero();
        assertThat(redis.hasKey("rt:user:" + user)).isFalse();
        assertThat(outcomes(user)).containsExactly("ok");

        List<EmailMessage> toOld = mailTo(old);
        assertThat(toOld).singleElement().satisfies(m -> {
            assertThat(m.tag()).isEqualTo("email_changed");
            assertThat(m.subject()).isEqualTo("Sheasy hesabınızın e-poçtu dəyişdirildi");
            assertThat(m.textBody()).contains(PiiMasker.maskEmail(newEmail)).contains("support@sheasy.az")
                    .doesNotContain(newEmail);
        });
        assertThat(mailTo(newEmail)).singleElement().satisfies(m -> {
            assertThat(m.tag()).isEqualTo("email_set_by_support");
            assertThat(m.subject()).isEqualTo("Sheasy hesabınızın e-poçtu bu ünvana dəyişdirildi");
            assertThat(m.textBody()).contains("support@sheasy.az");
            assertThat(CODE.matcher(m.textBody()).find()).isFalse();
            assertThat(m.textBody()).doesNotContain("http");
        });

        String logs = output.getOut();
        assertThat(logs).contains("support_action action=change_email actor=tural ticket=2027-001 userId=" + user + " outcome=ok");
        assertThat(logs).doesNotContain(newEmail).doesNotContain(old);
        assertThat(jdbc.queryForMap("SELECT * FROM support_actions WHERE user_id = ?", user).values().toString())
                .doesNotContain(newEmail).doesNotContain(old).doesNotContain("support-test.az").doesNotContain("example.com");
    }

    /** T3-C3. */
    @Test
    void appleRelayAddressSetsThePrivateRelayFlag() {
        UUID user = createUser();
        String relay = "r" + UUID.randomUUID().toString().substring(0, 8) + "@privaterelay.appleid.com";

        Http preview = support(path(user), body(relay, false));
        assertThat(preview.json().path("newEmailIsPrivateRelay").asBoolean()).isTrue();

        assertThat(support(path(user), body(relay, true)).status()).isEqualTo(200);
        assertThat(userRow(user).get("email_is_private_relay")).isEqualTo(true);
    }

    /** T3-C5: both notices in {@code users.locale}. */
    @ParameterizedTest
    @CsvSource({
            "ru, E-mail вашего аккаунта Sheasy изменён, E-mail вашего аккаунта Sheasy изменён на этот адрес",
            "en, The email of your Sheasy account was changed, The email of your Sheasy account was changed to this address",
            "az, Sheasy hesabınızın e-poçtu dəyişdirildi, Sheasy hesabınızın e-poçtu bu ünvana dəyişdirildi"})
    void noticesAreInTheUsersLocale(String locale, String oldSubject, String newSubject) {
        UUID user = createUser();
        jdbc.update("UPDATE users SET locale = ? WHERE id = ?", locale, user);
        String newEmail = freshEmail();

        assertThat(support(path(user), body(newEmail, true)).status()).isEqualTo(200);

        assertThat(mailTo(email(user))).singleElement().extracting(EmailMessage::subject).isEqualTo(oldSubject);
        assertThat(mailTo(newEmail)).singleElement().extracting(EmailMessage::subject).isEqualTo(newSubject);
    }

    /** T3-C6. */
    @Test
    void failedNoticeIsReportedAndTheChangeStays(CapturedOutput output) {
        UUID user = createUser();
        String newEmail = freshEmail();
        stub().setFailing(true);

        Http response = support(path(user), body(newEmail, true));

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("noticeOld").asText()).isEqualTo("failed");
        assertThat(response.json().path("noticeNew").asText()).isEqualTo("failed");
        assertThat(userRow(user).get("email")).isEqualTo(newEmail);
        assertThat(output.getOut()).contains("support_email_notice_failed userId=" + user + " target=old")
                .contains("support_email_notice_failed userId=" + user + " target=new");
    }

    /** §3.3 rule 6: a Redis failure after commit is reported, the change stays (as §3.2 rule 4). */
    @Test
    void redisFailureAfterCommitIsReported(CapturedOutput output) {
        UUID user = createUser();
        sessions.issue(user);
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        swapSessionRedis(down);
        String newEmail = freshEmail();

        Http response = support(path(user), body(newEmail, true));

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("redisCleanup").asText()).isEqualTo("failed");
        assertThat(userRow(user).get("email")).isEqualTo(newEmail);
        assertThat(output.getOut()).contains("support_revoke_redis_failed userId=" + user);
    }

    /** T3-C4: old tokens dead; sign-in by code to the new address opens the same account. */
    @Test
    void oldTokensStopWorkingAndTheNewAddressSignsInToTheSameAccount() {
        UUID user = createMaster();
        SessionService.Tokens old = sessions.issue(user);
        assertThat(me(old.accessToken()).status()).isEqualTo(200);
        clock.advance(Duration.ofSeconds(2));
        String newEmail = freshEmail();

        assertThat(support(path(user), body(newEmail, true)).status()).isEqualTo(200);

        assertThat(me(old.accessToken()).status()).isEqualTo(401);
        Http refreshed = post(apiPort, "/v1/auth/refresh", Map.of(), "{\"refreshToken\":\"" + old.refreshToken() + "\"}");
        assertThat(refreshed.status()).isEqualTo(401);
        assertThat(refreshed.code()).isEqualTo("INVALID_REFRESH_TOKEN");

        Http started = post(apiPort, "/v1/auth/email/start", Map.of(), "{\"email\":\"" + newEmail + "\",\"locale\":\"az\"}");
        assertThat(started.status()).isEqualTo(202);
        Http verified = post(apiPort, "/v1/auth/email/verify", Map.of(), "{\"challengeId\":\""
                + started.json().path("challengeId").asText() + "\",\"code\":\"" + lastCode(newEmail) + "\",\"locale\":\"az\","
                + "\"acceptedTermsVersion\":\"" + TERMS + "\",\"acceptedPrivacyPolicyVersion\":\"" + TERMS + "\"}");
        assertThat(verified.status()).as(verified.body()).isEqualTo(200);
        Http me = me(verified.json().path("accessToken").asText());
        assertThat(me.status()).isEqualTo(200);
        assertThat(me.json().path("id").asText()).isEqualTo(user.toString());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, newEmail)).isEqualTo(1);
    }

    /** T3-C7. */
    @Test
    void afterConfirmInAppDeletionIsLockedUntilChangedAtPlusSevenDays() {
        UUID user = createMaster();
        clock.advance(Duration.ofSeconds(2));
        Http response = support(path(user), body(freshEmail(), true));
        String lockedUntil = response.json().path("deletionLockedUntil").asText();
        String token = sessions.issue(user).accessToken();

        Http code = apiPost("/v1/me/deletion-code", token, "{\"locale\":\"az\"}");
        Http delete = raw(apiPort, "DELETE", "/v1/me", Map.of("Host", "127.0.0.1:" + apiPort, "Authorization", "Bearer " + token,
                "Content-Type", "application/json"), "{\"challengeId\":\"" + UUID.randomUUID() + "\",\"code\":\"123456\"}");

        for (Http locked : List.of(code, delete)) {
            assertThat(locked.status()).as(locked.body()).isEqualTo(409);
            assertThat(locked.code()).isEqualTo("DELETE_LOCKED_RECENT_EMAIL_CHANGE");
            assertThat(Instant.parse(locked.json().path("details").path("lockedUntil").asText()))
                    .isEqualTo(Instant.parse(lockedUntil));
        }
    }

    /** T3-C8: a parallel sign-up takes the address between the check and the commit. */
    @Test
    void uniqueViolationAtCommitIsEmailTakenAndRollsEverythingBack() {
        UUID user = createUser();
        addDevice(user);
        String newEmail = freshEmail();
        Map<String, Object> before = userRow(user);
        // The trigger inserts the competing user inside the UPDATE, so the real users_email_uq constraint fires.
        jdbc.execute("CREATE FUNCTION sup_t3_race() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN "
                + "INSERT INTO users (id, email, email_verified_at, tokens_valid_after, terms_accepted_at, terms_version, "
                + "privacy_policy_version) VALUES (gen_random_uuid(), NEW.email, now(), now(), now(), '2026-12-01', '2026-12-01'); "
                + "RETURN NEW; END $$");
        jdbc.execute("CREATE TRIGGER sup_t3_race BEFORE UPDATE OF email ON users FOR EACH ROW WHEN (OLD.id = '" + user
                + "') EXECUTE FUNCTION sup_t3_race()");
        try {
            Http response = support(path(user), body(newEmail, true));

            assertThat(response.status()).isEqualTo(409);
            assertThat(response.code()).isEqualTo("EMAIL_TAKEN");
        } finally {
            jdbc.execute("DROP TRIGGER sup_t3_race ON users");
            jdbc.execute("DROP FUNCTION sup_t3_race()");
        }
        assertThat(userRow(user)).isEqualTo(before);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?", Integer.class, newEmail)).isZero();
        assertThat(logRows(user)).isZero();
        assertThat(devices(user)).isEqualTo(1);
        assertThat(outcomes(user)).containsExactly("EMAIL_TAKEN");
        assertThat(mailTo(newEmail)).isEmpty();
    }

    /**
     * T3-C9: a thief's in-app change at step 3 cannot finish. His access token is already rejected ({@code 401}); even with
     * a fresh access token his refresh token is {@code 401 INVALID_REFRESH_TOKEN}.
     */
    @Test
    void unfinishedInAppChangeCannotBeConfirmedAfterTheSupportChange() {
        UUID user = createMaster();
        SessionService.Tokens thief = sessions.issue(user);
        String thiefEmail = freshEmail();
        Http step1 = apiPost("/v1/me/email/change", thief.accessToken(),
                "{\"newEmail\":\"" + thiefEmail + "\",\"locale\":\"az\"}");
        assertThat(step1.status()).as(step1.body()).isEqualTo(202);
        Http step2 = apiPost("/v1/me/email/verify-current", thief.accessToken(), "{\"challengeId\":\""
                + step1.json().path("challengeId").asText() + "\",\"code\":\"" + lastCode(email(user)) + "\"}");
        assertThat(step2.status()).as(step2.body()).isEqualTo(202);
        String confirmBody = "{\"challengeId\":\"" + step2.json().path("challengeId").asText() + "\",\"code\":\""
                + lastCode(thiefEmail) + "\",\"refreshToken\":\"" + thief.refreshToken() + "\"}";
        clock.advance(Duration.ofSeconds(2));
        String masterEmail = freshEmail();

        assertThat(support(path(user), body(masterEmail, true)).status()).isEqualTo(200);

        assertThat(apiPost("/v1/me/email/confirm", thief.accessToken(), confirmBody).status()).isEqualTo(401);
        clock.advance(Duration.ofSeconds(2));
        Http withFreshAccess = apiPost("/v1/me/email/confirm", sessionsAccess(user), confirmBody);
        assertThat(withFreshAccess.status()).isEqualTo(401);
        assertThat(withFreshAccess.code()).isEqualTo("INVALID_REFRESH_TOKEN");
        assertThat(userRow(user).get("email")).isEqualTo(masterEmail);
    }

    /** The whole path: script → curl (email on stdin, twice) → support port → change → audit. */
    @Test
    void scriptRunsTheCommandEndToEnd() throws Exception {
        UUID user = createUser();
        String newEmail = freshEmail();
        String input = newEmail + "\n" + newEmail.toUpperCase() + "\n";

        Script preview = runScript(input, "change-email", "--actor", "tural", "--ticket", "2027-003", "--user", user.toString());
        assertThat(preview.exit()).isZero();
        assertThat(preview.out()).contains("\"newEmail\":\"" + newEmail + "\"").contains("PREVIEW — nothing changed")
                .endsWith("OK\n");
        assertThat(userRow(user).get("email")).isEqualTo(email(user));

        Script done = runScript(input, "change-email", "--actor", "tural", "--ticket", "2027-003", "--user", user.toString(),
                "--confirm");
        assertThat(done.exit()).isZero();
        assertThat(done.out()).contains("\"emailMasked\":\"" + PiiMasker.maskEmail(newEmail) + "\"").doesNotContain(newEmail)
                .endsWith("OK\n");
        assertThat(userRow(user).get("email")).isEqualTo(newEmail);
        assertThat(outcomes(user)).containsExactly("preview", "ok");
    }

    private String sessionsAccess(UUID user) {
        return jwtService.issueAccessToken(user);
    }

    private Http me(String accessToken) {
        return raw(apiPort, "GET", "/v1/me", Map.of("Host", "127.0.0.1:" + apiPort, "Authorization", "Bearer " + accessToken),
                null);
    }

    private Http apiPost(String path, String accessToken, String body) {
        return post(apiPort, path, Map.of("Authorization", "Bearer " + accessToken), body);
    }

    private String lastCode(String address) {
        List<EmailMessage> messages = mailTo(address);
        assertThat(messages).as("emails to the address").isNotEmpty();
        Matcher matcher = CODE.matcher(messages.get(messages.size() - 1).textBody());
        assertThat(matcher.find()).isTrue();
        return matcher.group();
    }

    record Script(int exit, String out) {
    }

    private Script runScript(String input, String... args) throws IOException, InterruptedException {
        List<String> command = new ArrayList<>(List.of("bash", SupportScriptTest.SCRIPT.toString()));
        command.addAll(List.of(args));
        ProcessBuilder builder = new ProcessBuilder(command);
        builder.environment().put("SUPPORT_PORT", Integer.toString(port()));
        Process process = builder.start();
        process.getOutputStream().write(input.getBytes(StandardCharsets.UTF_8));
        process.getOutputStream().close();
        assertThat(process.waitFor(30, TimeUnit.SECONDS)).isTrue();
        return new Script(process.exitValue(), new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8));
    }
}
