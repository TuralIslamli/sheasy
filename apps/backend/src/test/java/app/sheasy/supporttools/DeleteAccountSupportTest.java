package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.auth.AccountDeletionService;
import app.sheasy.auth.SessionService;
import app.sheasy.common.logging.PiiMasker;
import app.sheasy.common.ratelimit.SlidingWindowCounter;
import java.nio.charset.StandardCharsets;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.util.ReflectionTestUtils;

/** SUP-T4 {@code delete-account} (specs/support-tools.md §3.5), AC T4-1…T4-7 and the limit {@code sup:rl:delete}. */
class DeleteAccountSupportTest extends SupportPortTestBase {

    private static final List<String> REDIS_KEYS = List.of("rt:user:", "otp:user:account_deletion:", "otp:user:email_change:",
            "logoutall:user:");

    @Autowired
    SessionService sessions;

    @Autowired
    SlidingWindowCounter counter;

    @Autowired
    AccountDeletionService deletions;

    static String path(UUID user) {
        return "/internal/support/v1/accounts/" + user + "/delete";
    }

    private Http preview(UUID user) {
        return support(path(user), "{\"confirm\":false}");
    }

    private Http confirm(UUID user) {
        return support(path(user), "{\"confirm\":true}");
    }

    private boolean userExists(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM users WHERE id = ?", Integer.class, user) == 1;
    }

    private UUID businessOf(UUID user) {
        return jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ? AND role = 'owner'", UUID.class,
                user);
    }

    private String slugOf(UUID business) {
        return jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
    }

    private List<String> outcomes(UUID user) {
        return jdbc.queryForList("SELECT outcome FROM support_actions WHERE user_id = ? ORDER BY at", String.class, user);
    }

    private void logEmailChange(UUID user, Instant at) {
        jdbc.update("INSERT INTO email_change_log (id, user_id, changed_at, old_email_hash, new_email_hash) "
                + "VALUES (?, ?, ?, repeat('a', 64), repeat('b', 64))", UUID.randomUUID(), user, Timestamp.from(at));
    }

    /** 2 clients, 1 appointment, 1 service, a device, a Google identity. */
    private void fill(UUID user) {
        UUID business = businessOf(user);
        UUID service = UUID.randomUUID();
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, 'Manicure', 30, 20)",
                service, business);
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Aysel')", client, business);
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Nigar')", UUID.randomUUID(), business);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, starts_at, "
                + "ends_at, source) VALUES (?, ?, ?, ?, 'Manicure', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')",
                UUID.randomUUID(), business, client, service);
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), user, "g-" + user);
        addDevice(user);
    }

    private void fillRedis(UUID user) {
        sessions.issue(user);
        for (String prefix : REDIS_KEYS.subList(1, REDIS_KEYS.size())) {
            redis.opsForValue().set(prefix + user, "1", Duration.ofHours(1));
        }
    }

    /** T4-1 (both modes): 6 days old → locked, nothing deleted, refusal audited. */
    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void recentEmailChangeLocksPreviewAndConfirm(boolean confirm) {
        UUID user = createMaster();
        Instant changedAt = clock.instant().minus(Duration.ofDays(6)).truncatedTo(java.time.temporal.ChronoUnit.MICROS);
        logEmailChange(user, changedAt);

        Http response = support(path(user), "{\"confirm\":" + confirm + "}");

        assertThat(response.status()).isEqualTo(409);
        assertThat(response.code()).isEqualTo("DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        assertThat(Instant.parse(response.json().path("details").path("lockedUntil").asText()))
                .isEqualTo(changedAt.plus(Duration.ofDays(7)));
        assertThat(userExists(user)).isTrue();
        assertThat(outcomes(user)).containsExactly("DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        assertThat(redis.opsForZSet().zCard(SupportDeletionService.DELETE_LIMIT_KEY)).isZero();
    }

    /** T4-2. */
    @Test
    void emailChangeSevenDaysAndOneMinuteAgoAllowsDeletion() {
        UUID user = createMaster();
        logEmailChange(user, clock.instant().minus(Duration.ofDays(7).plusMinutes(1)));

        assertThat(preview(user).status()).isEqualTo(200);
        assertThat(confirm(user).status()).isEqualTo(200);
        assertThat(userExists(user)).isFalse();
    }

    /** T4-3. */
    @Test
    void previewCountsAndDeletesNothing() {
        UUID user = createMaster();
        UUID business = businessOf(user);
        fill(user);

        Http response = preview(user);

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("preview").asBoolean()).isTrue();
        assertThat(response.json().path("userId").asText()).isEqualTo(user.toString());
        assertThat(response.json().path("businessId").asText()).isEqualTo(business.toString());
        assertThat(response.json().path("slug").asText()).isEqualTo(slugOf(business));
        assertThat(response.json().path("emailMasked").asText()).isEqualTo(PiiMasker.maskEmail(email(user)));
        assertThat(response.json().path("linkedProviders").toString()).isEqualTo("[\"google\"]");
        assertThat(response.json().path("counts").path("clients").asInt()).isEqualTo(2);
        assertThat(response.json().path("counts").path("appointments").asInt()).isEqualTo(1);
        assertThat(response.json().path("counts").path("services").asInt()).isEqualTo(1);
        assertThat(response.body()).doesNotContain(email(user)).doesNotContain("Aysel").doesNotContain("Manicure");
        assertThat(userExists(user)).isTrue();
        assertThat(outcomes(user)).containsExactly("preview");
    }

    @Test
    void previewOfAccountWithoutBusinessIsZeros() {
        UUID user = createUser();

        Http response = preview(user);

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().hasNonNull("businessId")).isFalse();
        assertThat(response.json().path("counts").path("clients").asInt()).isZero();
    }

    /** T4-14 (QA): the keys are absent, not {@code null}; every count is 0. */
    @Test
    void previewOfAccountWithoutBusinessOmitsBusinessIdAndSlug() {
        UUID user = createUser();

        Http response = preview(user);

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().has("businessId")).as(response.body()).isFalse();
        assertThat(response.json().has("slug")).as(response.body()).isFalse();
        assertThat(response.body()).doesNotContain("\"businessId\"").doesNotContain("\"slug\"");
        assertThat(response.json().path("counts").path("clients").asInt()).isZero();
        assertThat(response.json().path("counts").path("appointments").asInt()).isZero();
        assertThat(response.json().path("counts").path("services").asInt()).isZero();
    }

    /**
     * T4-9 (QA): with 5 deletions in the window the limit is checked first — an unknown user and a locked user also get
     * {@code 429} on confirm, with no audit row; previews still answer as usual.
     */
    @Test
    void fullDeleteWindowRefusesConfirmBeforeNotFoundAndLockButNotPreviews(CapturedOutput output) {
        for (int i = 0; i < 5; i++) {
            counter.add(SupportDeletionService.DELETE_LIMIT_KEY, SupportDeletionService.DELETE_WINDOW);
        }
        UUID unknown = UUID.randomUUID();
        UUID locked = createMaster();
        logEmailChange(locked, clock.instant().minus(Duration.ofDays(1)));
        UUID free = createMaster();

        for (UUID user : List.of(unknown, locked, free)) {
            Http limited = confirm(user);
            assertThat(limited.status()).as(limited.body()).isEqualTo(429);
            assertThat(limited.code()).isEqualTo("RATE_LIMITED");
            assertThat(Long.parseLong(limited.headers().get("retry-after"))).isPositive();
            assertThat(auditRows(user)).isZero();
        }
        assertThat(userExists(locked)).isTrue();
        assertThat(userExists(free)).isTrue();
        assertThat(output.getOut().lines().filter(line -> line.contains("support_rejected reason=rate_limited"))).hasSize(3);

        assertThat(preview(free).status()).isEqualTo(200);
        assertThat(preview(locked).code()).isEqualTo("DELETE_LOCKED_RECENT_EMAIL_CHANGE");
        assertThat(preview(unknown).code()).isEqualTo("NOT_FOUND");
        assertThat(redis.opsForZSet().zCard(SupportDeletionService.DELETE_LIMIT_KEY)).isEqualTo(5);
    }

    /** T4-10 (QA): previews, 409, 404 and a failed confirm do not count — 5 deletions still pass, the 6th is 429. */
    @Test
    void refusedAndFailedConfirmsDoNotCountTowardsTheDeleteLimit() {
        UUID locked = createMaster();
        logEmailChange(locked, clock.instant().minus(Duration.ofDays(1)));
        assertThat(confirm(locked).status()).isEqualTo(409);
        assertThat(preview(locked).status()).isEqualTo(409);
        assertThat(confirm(UUID.randomUUID()).status()).isEqualTo(404);
        UUID failing = createMaster();
        jdbc.execute("CREATE FUNCTION sup_t4_qa_fail() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN "
                + "RAISE EXCEPTION 'sup_t4_qa_fail'; END $$");
        jdbc.execute("CREATE TRIGGER sup_t4_qa_fail BEFORE DELETE ON users FOR EACH ROW WHEN (OLD.id = '" + failing
                + "') EXECUTE FUNCTION sup_t4_qa_fail()");
        try {
            assertThat(confirm(failing).status()).isEqualTo(500);
        } finally {
            jdbc.execute("DROP TRIGGER sup_t4_qa_fail ON users");
            jdbc.execute("DROP FUNCTION sup_t4_qa_fail()");
        }

        for (int i = 0; i < 5; i++) {
            UUID user = createMaster();
            assertThat(preview(user).status()).isEqualTo(200);
            assertThat(confirm(user).status()).as("deletion " + (i + 1)).isEqualTo(200);
        }
        UUID sixth = createMaster();
        assertThat(confirm(sixth).status()).isEqualTo(429);
        assertThat(userExists(sixth)).isTrue();
        assertThat(userExists(failing)).isTrue();
    }

    /** T4-13 (QA): the callback runs inside the delete transaction — it throws after writing → nothing deleted, no row. */
    @Test
    void callbackFailureRollsBackTheDeletionAndTheRowItWrote() {
        UUID user = createMaster();
        UUID business = businessOf(user);
        fill(user);

        assertThatThrownBy(() -> deletions.deleteBySupport(user, () -> {
            jdbc.update("INSERT INTO support_actions (id, at, actor, ticket_no, action, user_id, outcome) "
                    + "VALUES (gen_random_uuid(), now(), 'tural', ?, 'delete_account', ?, 'ok')", TICKET, user);
            assertThat(userExists(user)).as("callback sees the deletion of its own transaction").isFalse();
            throw new IllegalStateException("audit failed");
        })).isInstanceOf(IllegalStateException.class);

        assertThat(userExists(user)).isTrue();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM businesses WHERE id = ?", Integer.class, business)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM clients WHERE business_id = ?", Integer.class, business))
                .isEqualTo(2);
        assertThat(auditRows(user)).isZero();
    }

    /** T4-4, T4-5, T4-7. */
    @Test
    void confirmDeletesEverythingKeepsSlugsReservedAndAuditsOk(CapturedOutput output) {
        UUID user = createMaster();
        UUID business = businessOf(user);
        String slug = slugOf(business);
        fill(user);
        fillRedis(user);
        logEmailChange(user, clock.instant().minus(Duration.ofDays(30)));

        Http response = confirm(user);

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("preview").asBoolean()).isFalse();
        assertThat(response.json().path("businessId").asText()).isEqualTo(business.toString());
        assertThat(response.json().path("redisCleanup").asText()).isEqualTo("ok");
        assertThat(response.json().path("deletedAt").asText()).endsWith("Z");
        assertThat(response.body()).doesNotContain(email(user));

        assertThat(userExists(user)).isFalse();
        for (String table : List.of("businesses", "business_members", "services", "clients", "appointments")) {
            String column = table.equals("businesses") ? "id" : "business_id";
            assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE " + column + " = ?", Integer.class,
                    business)).as(table).isZero();
        }
        for (String table : List.of("devices", "auth_identities", "email_change_log")) {
            assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE user_id = ?", Integer.class, user))
                    .as(table).isZero();
        }
        assertThat(jdbc.queryForList("SELECT business_id FROM business_slugs WHERE slug = ?", slug)).singleElement()
                .satisfies(row -> assertThat(row.get("business_id")).isNull());
        for (String prefix : REDIS_KEYS) {
            assertThat(redis.hasKey(prefix + user)).as(prefix).isFalse();
        }
        assertThat(jdbc.queryForMap("SELECT actor, action, ticket_no, outcome FROM support_actions WHERE user_id = ?", user))
                .containsExactlyInAnyOrderEntriesOf(Map.of("actor", "tural", "action", "delete_account", "ticket_no", TICKET,
                        "outcome", "ok"));
        assertThat(output.getOut()).contains("support_action action=delete_account actor=tural ticket=2027-001 userId=" + user
                + " outcome=ok").doesNotContain(email(user));

        // T4-5
        Http page = raw(apiPort, "GET", "/v1/public/masters/" + slug, Map.of("Host", "127.0.0.1:" + apiPort), null);
        assertThat(page.status()).isEqualTo(404);
        assertThat(page.code()).isEqualTo("MASTER_NOT_FOUND");
        UUID other = createMaster();
        Http taken = raw(apiPort, "PUT", "/v1/me/profile/slug", Map.of("Host", "127.0.0.1:" + apiPort, "Authorization",
                "Bearer " + sessions.issue(other).accessToken(), "Content-Type", "application/json"), "{\"slug\":\"" + slug + "\"}");
        assertThat(taken.status()).isEqualTo(409);
        assertThat(taken.code()).isEqualTo("SLUG_TAKEN");

        // T4-7
        Http again = confirm(user);
        assertThat(again.status()).isEqualTo(404);
        assertThat(again.code()).isEqualTo("NOT_FOUND");
        assertThat(outcomes(user)).containsExactly("ok", "NOT_FOUND");
    }

    /** T4-6: the delete transaction fails → nothing deleted, no audit row (500 is not recorded, §5.3 rule 4). */
    @Test
    void failedDeleteTransactionDeletesNothingAndLeavesNoOkRow() {
        UUID user = createMaster();
        UUID business = businessOf(user);
        fill(user);
        jdbc.execute("CREATE FUNCTION sup_t4_fail() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN "
                + "RAISE EXCEPTION 'sup_t4_fail'; END $$");
        jdbc.execute("CREATE TRIGGER sup_t4_fail BEFORE DELETE ON users FOR EACH ROW WHEN (OLD.id = '" + user
                + "') EXECUTE FUNCTION sup_t4_fail()");
        Http response;
        try {
            response = confirm(user);
        } finally {
            jdbc.execute("DROP TRIGGER sup_t4_fail ON users");
            jdbc.execute("DROP FUNCTION sup_t4_fail()");
        }

        assertThat(response.status()).isEqualTo(500);
        assertThat(response.code()).isEqualTo("INTERNAL_ERROR");
        assertThat(userExists(user)).isTrue();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM clients WHERE business_id = ?", Integer.class, business))
                .isEqualTo(2);
        assertThat(outcomes(user)).isEmpty();
        assertThat(redis.opsForZSet().zCard(SupportDeletionService.DELETE_LIMIT_KEY)).isZero();
    }

    @Test
    void unknownUserIsNotFoundAndAudited() {
        UUID unknown = UUID.randomUUID();

        assertThat(preview(unknown).status()).isEqualTo(404);
        assertThat(confirm(unknown).code()).isEqualTo("NOT_FOUND");
        assertThat(outcomes(unknown)).containsExactly("NOT_FOUND", "NOT_FOUND");
    }

    /** SUP-T4 PO addition (S-SEC-1f, second half): the 6th executed deletion in 24 h → 429, nothing deleted. */
    @Test
    void sixthConfirmedDeletionWithin24HoursIsRateLimitedPreviewsDoNotCount(CapturedOutput output) {
        for (int i = 0; i < 5; i++) {
            UUID user = createMaster();
            assertThat(preview(user).status()).isEqualTo(200);
            assertThat(support(i % 2 == 0 ? "tural" : "rufat", path(user), "{\"confirm\":true}").status()).isEqualTo(200);
            clock.advance(Duration.ofHours(1));
        }
        UUID sixth = createMaster();
        assertThat(preview(sixth).status()).isEqualTo(200);

        Http limited = support("rufat", path(sixth), "{\"confirm\":true}");

        assertThat(limited.status()).isEqualTo(429);
        assertThat(limited.code()).isEqualTo("RATE_LIMITED");
        // The first deletion leaves the window 24 h after it: 5 h have passed since then.
        assertThat(Long.parseLong(limited.headers().get("retry-after"))).isEqualTo(Duration.ofHours(19).toSeconds());
        assertThat(userExists(sixth)).isTrue();
        assertThat(outcomes(sixth)).containsExactly("preview");
        assertThat(output.getOut()).contains("support_rejected reason=rate_limited");

        clock.advance(Duration.ofHours(19));
        assertThat(confirm(sixth).status()).isEqualTo(200);
        assertThat(userExists(sixth)).isFalse();
    }

    /** §2.4 rule 7: fail closed — Redis down for {@code sup:rl:delete} → 500, nothing deleted, no audit row. */
    @Test
    void redisDownForTheDeleteLimitIsInternalErrorAndDeletesNothing() {
        UUID user = createMaster();
        StringRedisTemplate partlyDown = Mockito.mock(StringRedisTemplate.class, invocation -> {
            Object[] args = invocation.getRawArguments();
            if (args.length > 1 && args[1] instanceof List<?> keys && keys.contains(SupportDeletionService.DELETE_LIMIT_KEY)) {
                throw new RedisConnectionFailureException("down");
            }
            return invocation.getMethod().invoke(redis, args);
        });
        ReflectionTestUtils.setField(counter, "redis", partlyDown);
        Http response;
        try {
            response = confirm(user);
        } finally {
            ReflectionTestUtils.setField(counter, "redis", redis);
        }

        assertThat(response.status()).isEqualTo(500);
        assertThat(response.code()).isEqualTo("INTERNAL_ERROR");
        assertThat(userExists(user)).isTrue();
        assertThat(outcomes(user)).isEmpty();
    }

    /** Leyla L-3: recording the executed deletion in {@code sup:rl:delete} fails after commit → still 200, logged. */
    @Test
    void deleteLimitRecordFailureAfterCommitStillAnswersOk(CapturedOutput output) {
        UUID user = createMaster();
        Object add = ReflectionTestUtils.getField(SlidingWindowCounter.class, "ADD");
        StringRedisTemplate addDown = Mockito.mock(StringRedisTemplate.class, invocation -> {
            Object[] args = invocation.getRawArguments();
            if (args.length > 0 && args[0] == add) {
                throw new RedisConnectionFailureException("down");
            }
            return invocation.getMethod().invoke(redis, args);
        });
        ReflectionTestUtils.setField(counter, "redis", addDown);
        Http response;
        try {
            response = confirm(user);
        } finally {
            ReflectionTestUtils.setField(counter, "redis", redis);
        }

        assertThat(response.status()).isEqualTo(200);
        assertThat(userExists(user)).isFalse();
        assertThat(outcomes(user)).containsExactly("ok");
        assertThat(redis.opsForZSet().zCard(SupportDeletionService.DELETE_LIMIT_KEY)).isZero();
        assertThat(output.getOut().lines().filter(line -> line.contains("support_delete_limit_record_failed")))
                .singleElement().asString().contains("ERROR").contains("userId=" + user);
        assertThat(output.getOut()).doesNotContain(email(user));
    }

    /** §3.5 rule 4: a Redis failure after commit is reported, the account stays deleted. */
    @Test
    void redisCleanupFailureIsReported() {
        UUID user = createMaster();
        Object target = org.springframework.test.util.AopTestUtils.getTargetObject(sessions);
        StringRedisTemplate down = Mockito.mock(StringRedisTemplate.class);
        Mockito.when(down.opsForZSet()).thenThrow(new RedisConnectionFailureException("down"));
        ReflectionTestUtils.setField(target, "redis", down);
        Http response;
        try {
            response = confirm(user);
        } finally {
            ReflectionTestUtils.setField(target, "redis", redis);
        }

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("redisCleanup").asText()).isEqualTo("failed");
        assertThat(userExists(user)).isFalse();
    }

    /** The whole path: script → curl → support port → deletion → audit. */
    @Test
    void scriptRunsTheCommandEndToEnd() throws Exception {
        UUID user = createMaster();

        Script preview = runScript("delete-account", "--actor", "tural", "--ticket", "2027-004", "--user", user.toString());
        assertThat(preview.exit()).isZero();
        assertThat(preview.out()).contains("\"counts\"").contains("PREVIEW — nothing changed").endsWith("OK\n");
        assertThat(userExists(user)).isTrue();

        Script done = runScript("delete-account", "--actor", "tural", "--ticket", "2027-004", "--user", user.toString(),
                "--confirm");
        assertThat(done.exit()).isZero();
        assertThat(done.out()).contains("\"deletedAt\"").endsWith("OK\n");
        assertThat(userExists(user)).isFalse();

        Script again = runScript("delete-account", "--actor", "tural", "--ticket", "2027-004", "--user", user.toString(),
                "--confirm");
        assertThat(again.exit()).isEqualTo(1);
        assertThat(again.out()).endsWith("ERROR NOT_FOUND\n");
    }

    record Script(int exit, String out) {
    }

    private Script runScript(String... args) throws Exception {
        List<String> command = new ArrayList<>(List.of("bash", SupportScriptTest.SCRIPT.toString()));
        command.addAll(List.of(args));
        ProcessBuilder builder = new ProcessBuilder(command).redirectInput(ProcessBuilder.Redirect.from(
                java.nio.file.Path.of("/dev/null").toFile()));
        builder.environment().put("SUPPORT_PORT", Integer.toString(port()));
        Process process = builder.start();
        assertThat(process.waitFor(30, TimeUnit.SECONDS)).isTrue();
        return new Script(process.exitValue(), new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8));
    }
}
