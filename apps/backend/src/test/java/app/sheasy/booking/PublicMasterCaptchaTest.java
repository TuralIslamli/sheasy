package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.support.SpecSchemaContract;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MvcResult;

/**
 * {@code BOOKING_CAPTCHA_ENABLED=true} (default false: PublicMastersApiTest, PublicBookingApiTest). Turnstile siteverify
 * is a local stub server: no call leaves the machine. The same context also extends {@code ALLOWED_MOBILE_PREFIXES} by
 * {@code 12} (BOOKING-02 rule 3: a config change, no code change), so no extra Spring context is started.
 */
@ExtendWith(OutputCaptureExtension.class)
@TestPropertySource(properties = {"sheasy.booking.captcha-enabled=true", "sheasy.booking.turnstile-secret-key=test-turnstile-secret",
        "sheasy.phone.allowed-mobile-prefixes=10,12,50,51,55,60,70,77,99"})
class PublicMasterCaptchaTest extends BookingTestBase {

    private static final AtomicReference<String> ANSWER = new AtomicReference<>("{\"success\":true}");
    private static final AtomicReference<Long> DELAY_MILLIS = new AtomicReference<>(0L);
    private static final List<String> CALLS = new CopyOnWriteArrayList<>();
    private static final HttpServer SITEVERIFY = start();

    @DynamicPropertySource
    static void siteverify(DynamicPropertyRegistry registry) {
        registry.add("sheasy.booking.turnstile-url", () -> "http://127.0.0.1:" + SITEVERIFY.getAddress().getPort() + "/siteverify");
    }

    @BeforeEach
    void reset() {
        ANSWER.set("{\"success\":true}");
        DELAY_MILLIS.set(0L);
        CALLS.clear();
    }

    @Test
    void captchaRequiredFollowsTheFlag() throws Exception {
        Master m = master();

        MvcResult result = mvc.perform(get("/v1/public/masters/" + m.slug()).with(r -> {
            r.setRemoteAddr(randomIp());
            return r;
        })).andReturn();

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(SpecSchemaContract.assertConforms("PublicMaster", result.getResponse().getContentAsString())
                .path("captchaRequired").asBoolean()).isTrue();
    }

    @Test
    void missingTokenIsCaptchaInvalidWithoutACall() throws Exception {
        Master m = master();
        error(book(m, body(m, WEDNESDAY_10)), 400, "CAPTCHA_INVALID");
        Map<String, Object> blank = withToken(body(m, WEDNESDAY_10), " ");
        error(book(m, blank), 400, "CAPTCHA_INVALID");
        assertThat(CALLS).isEmpty();
    }

    @Test
    void rejectedTokenIsCaptchaInvalid() throws Exception {
        Master m = master();
        ANSWER.set("{\"success\":false,\"error-codes\":[\"invalid-input-response\"]}");
        error(book(m, withToken(body(m, WEDNESDAY_10), "bad-token")), 400, "CAPTCHA_INVALID");
        ANSWER.set("not json");
        error(book(m, withToken(body(m, WEDNESDAY_10), "bad-token")), 400, "CAPTCHA_INVALID");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    @Test
    void slowSiteverifyIsCaptchaInvalidAndLogged(CapturedOutput output) throws Exception {
        Master m = master();
        DELAY_MILLIS.set(4_000L);
        long started = System.nanoTime();

        error(book(m, withToken(body(m, WEDNESDAY_10), "slow-marker-token")), 400, "CAPTCHA_INVALID");

        assertThat((System.nanoTime() - started) / 1_000_000).isLessThan(3_900);
        assertThat(output.getAll()).contains("captcha_verify_error").doesNotContain("slow-marker-token", "test-turnstile-secret");
    }

    @Test
    void acceptedTokenBooksAndIsSentWithTheSecretButWithoutTheIp() throws Exception {
        Master m = master();
        // +99412… is allowed here only because the config adds 12.
        created(book(m, withToken(body(m, WEDNESDAY_10, "Aysel", "+994121234567"), "good-token")));

        assertThat(CALLS).hasSize(1);
        assertThat(CALLS.get(0)).isEqualTo("secret=test-turnstile-secret&response=good-token");
    }

    @Test
    void replayDoesNotCallSiteverifyAgain() throws Exception {
        Master m = master();
        Map<String, Object> body = withToken(body(m, WEDNESDAY_10), "good-token");
        String key = UUID.randomUUID().toString();
        String device = UUID.randomUUID().toString();
        String first = created(book(m.slug(), body, key, device, randomIp())).toString();

        ANSWER.set("{\"success\":false}");
        body.put("captchaToken", "expired-token");
        assertThat(created(book(m.slug(), body, key, device, randomIp())).toString()).isEqualTo(first);
        assertThat(CALLS).hasSize(1);
    }

    private static Map<String, Object> withToken(Map<String, Object> body, String token) {
        body.put("captchaToken", token);
        return body;
    }

    private static HttpServer start() {
        try {
            HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
            server.createContext("/siteverify", exchange -> {
                CALLS.add(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
                try {
                    Thread.sleep(DELAY_MILLIS.get());
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
                byte[] answer = ANSWER.get().getBytes(StandardCharsets.UTF_8);
                exchange.getResponseHeaders().add("Content-Type", "application/json");
                exchange.sendResponseHeaders(200, answer.length);
                exchange.getResponseBody().write(answer);
                exchange.close();
            });
            server.start();
            return server;
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
