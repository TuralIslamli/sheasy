package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.auth.email.EmailMessage;
import app.sheasy.auth.email.EmailSender;
import app.sheasy.auth.email.StubEmailSender;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import app.sheasy.support.TestEndpoints;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.redis.connection.RedisConnection;
import org.springframework.data.redis.core.RedisCallback;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.support.TransactionTemplate;

/** Clean Redis, stub sender and cap cache before every test; helpers for the email sign-in flow. */
abstract class AuthIntegrationTest extends IntegrationTest {

    static final ObjectMapper JSON = new ObjectMapper();
    static final Pattern CODE = Pattern.compile("(?<![0-9])[0-9]{6}(?![0-9])");
    static final String TERMS = "2026-12-01";
    /** Default client IP of verify calls in tests (start calls pass their own). */
    static final String VERIFY_IP = "198.51.100.200";

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    TransactionTemplate transactions;

    @Autowired
    EmailSender emailSender;

    @Autowired
    EmailDailyCap dailyCap;

    @Autowired
    TestEndpoints.SwitchableAccountCreationHook creationHook;

    @BeforeEach
    void cleanAuthState() {
        redis.execute((RedisCallback<Object>) connection -> {
            flush(connection);
            return null;
        });
        stub().clear();
        stub().setFailing(false);
        dailyCap.invalidateCache();
        creationHook.set(null);
    }

    @AfterEach
    void resetHook() {
        creationHook.set(null);
        stub().setFailing(false);
    }

    private static void flush(RedisConnection connection) {
        connection.serverCommands().flushDb();
    }

    StubEmailSender stub() {
        return (StubEmailSender) emailSender;
    }

    static String newEmail() {
        return "m" + UUID.randomUUID().toString().replace("-", "").substring(0, 12) + "@gmail.com";
    }

    MvcResult start(String email, String ip) throws Exception {
        return mvc.perform(post("/v1/auth/email/start").contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"" + email + "\",\"locale\":\"az\"}").with(request -> {
                    request.setRemoteAddr(ip);
                    return request;
                })).andReturn();
    }

    /** Starts and returns the challenge id; fails unless 202. */
    String startOk(String email, String ip) throws Exception {
        MvcResult result = start(email, ip);
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(202);
        return SpecSchemaContract.assertConforms("OtpChallengeResponse", body(result)).path("challengeId").asText();
    }

    MvcResult verify(String challengeId, String code, String terms, String ip) throws Exception {
        return mvc.perform(post("/v1/auth/email/verify").contentType(MediaType.APPLICATION_JSON)
                .content("{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code + "\",\"locale\":\"az\","
                        + "\"acceptedTermsVersion\":\"" + terms + "\",\"acceptedPrivacyPolicyVersion\":\"" + TERMS + "\"}")
                .with(request -> {
                    request.setRemoteAddr(ip);
                    return request;
                })).andReturn();
    }

    MvcResult verify(String challengeId, String code) throws Exception {
        return verify(challengeId, code, TERMS, VERIFY_IP);
    }

    /** Full sign-in by email code; returns the AuthSessionResponse. */
    JsonNode signIn(String email, String ip) throws Exception {
        String challengeId = startOk(email, ip);
        MvcResult result = verify(challengeId, lastCode(email));
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(200);
        return SpecSchemaContract.assertConforms("AuthSessionResponse", body(result));
    }

    String lastCode(String email) {
        List<EmailMessage> messages = stub().messagesTo(email);
        assertThat(messages).as("emails to the address").isNotEmpty();
        Matcher matcher = CODE.matcher(messages.get(messages.size() - 1).textBody());
        assertThat(matcher.find()).isTrue();
        return matcher.group();
    }

    static String wrong(String code) {
        return String.format("%06d", (Integer.parseInt(code) + 1) % 1_000_000);
    }

    static String body(MvcResult result) throws Exception {
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    static JsonNode json(MvcResult result) throws Exception {
        return JSON.readTree(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
    }

    static String sha256(String value) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
    }

    UUID userIdByEmail(String email) {
        return jdbc.queryForObject("SELECT id FROM users WHERE email = ?", UUID.class, email);
    }

    /** User with a business (R1 invariant), with the given email. */
    UUID createUserWithEmail(String email) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO users (id, email, email_verified_at, tokens_valid_after, terms_accepted_at, terms_version, "
                + "privacy_policy_version) VALUES (?, ?, now(), now() - interval '1 hour', now(), '2026-01-01', '2026-01-01')",
                id, email);
        createBusiness(id);
        return id;
    }

    /**
     * Runs {@code inTransaction} in a transaction on another thread (row of {@code user} locked {@code FOR UPDATE}
     * first) and commits it only after {@code whileHeld} has run here.
     */
    void holdingUserRow(UUID user, Runnable inTransaction, ThrowingRunnable whileHeld) throws Exception {
        CountDownLatch locked = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        CompletableFuture<Void> holder = CompletableFuture.runAsync(() -> transactions.executeWithoutResult(status -> {
            jdbc.queryForList("SELECT 1 FROM users WHERE id = ? FOR UPDATE", user);
            inTransaction.run();
            locked.countDown();
            try {
                assertThat(release.await(10, TimeUnit.SECONDS)).isTrue();
            } catch (InterruptedException e) {
                throw new IllegalStateException(e);
            }
        }));
        assertThat(locked.await(10, TimeUnit.SECONDS)).isTrue();
        try {
            whileHeld.run();
        } finally {
            release.countDown();
            holder.get(10, TimeUnit.SECONDS);
        }
    }

    /** Waits until some session of this database waits for a lock (the request under test reached the locked row). */
    static void awaitLockWaiter(JdbcTemplate jdbc) throws InterruptedException {
        for (int i = 0; i < 200; i++) {
            if (jdbc.queryForObject("SELECT count(*) FROM pg_stat_activity WHERE wait_event_type = 'Lock' "
                    + "AND datname = current_database()", Integer.class) > 0) {
                return;
            }
            Thread.sleep(50);
        }
        throw new AssertionError("nobody waits for the row lock");
    }

    interface ThrowingRunnable {
        void run() throws Exception;
    }
}
