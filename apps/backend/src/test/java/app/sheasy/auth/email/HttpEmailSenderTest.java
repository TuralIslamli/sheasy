package app.sheasy.auth.email;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/** HTTP adapter skeleton against a local fake provider (no real email is sent). */
class HttpEmailSenderTest {

    private static final ObjectMapper MAPPER = JsonMapper.builder().build();
    private static final EmailMessage MESSAGE = new EmailMessage("aynur@gmail.com", "Subject", "Body 123456",
            "<p>Body 123456</p>", "sign_in");

    private HttpServer server;

    @AfterEach
    void stop() {
        if (server != null) {
            server.stop(0);
        }
    }

    @Test
    void postsJsonWithBearerKeyAndAccepts2xx() throws Exception {
        AtomicReference<String> body = new AtomicReference<>();
        AtomicReference<String> auth = new AtomicReference<>();
        URI url = serve(202, Duration.ZERO, body, auth);

        sender(url, Duration.ofSeconds(5)).send(MESSAGE);

        assertThat(auth.get()).isEqualTo("Bearer test-key");
        assertThat(MAPPER.readTree(body.get()).path("to").asString()).isEqualTo("aynur@gmail.com");
        assertThat(MAPPER.readTree(body.get()).path("from").asString()).isEqualTo("Sheasy <no-reply@sheasy.az>");
        assertThat(MAPPER.readTree(body.get()).path("tag").asString()).isEqualTo("sign_in");
    }

    @Test
    void non2xxIsSendFailureWithoutDetails() throws Exception {
        URI url = serve(500, Duration.ZERO, new AtomicReference<>(), new AtomicReference<>());
        assertThatThrownBy(() -> sender(url, Duration.ofSeconds(5)).send(MESSAGE))
                .isInstanceOf(EmailSendException.class)
                .hasMessageNotContaining("aynur").hasMessageNotContaining("123456");
    }

    @Test
    void slowProviderIsTimeout() throws Exception {
        URI url = serve(200, Duration.ofSeconds(3), new AtomicReference<>(), new AtomicReference<>());
        long started = System.nanoTime();
        assertThatThrownBy(() -> sender(url, Duration.ofMillis(300)).send(MESSAGE)).isInstanceOf(EmailSendException.class);
        assertThat(Duration.ofNanos(System.nanoTime() - started)).isLessThan(Duration.ofSeconds(2));
    }

    @Test
    void defaultTimeoutIsFiveSeconds() {
        assertThat(HttpEmailSender.TIMEOUT).isEqualTo(Duration.ofSeconds(5));
    }

    private static HttpEmailSender sender(URI url, Duration timeout) {
        return new HttpEmailSender(url, "test-key", "Sheasy <no-reply@sheasy.az>", MAPPER, timeout);
    }

    private URI serve(int status, Duration delay, AtomicReference<String> body, AtomicReference<String> auth)
            throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/send", exchange -> {
            body.set(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            auth.set(exchange.getRequestHeaders().getFirst("Authorization"));
            try {
                Thread.sleep(delay.toMillis());
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
            exchange.sendResponseHeaders(status, -1);
            exchange.close();
        });
        server.start();
        return URI.create("http://127.0.0.1:" + server.getAddress().getPort() + "/send");
    }
}
