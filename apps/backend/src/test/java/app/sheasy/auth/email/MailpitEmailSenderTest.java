package app.sheasy.auth.email;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/** Local mailbox sender (D-72) against a fake Mailpit; no real email is sent. */
class MailpitEmailSenderTest {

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
    void urlIsFixedToLoopback() {
        assertThat(MailpitEmailSender.URL).hasToString("http://127.0.0.1:8025/api/v1/send");
    }

    @Test
    void postsMailpitSendRequest() throws Exception {
        AtomicReference<String> body = new AtomicReference<>();
        new MailpitEmailSender(serve(200, body), MAPPER).send(MESSAGE);

        JsonNode json = MAPPER.readTree(body.get());
        assertThat(json.path("From").path("Email").asString()).isEqualTo("no-reply@sheasy.az");
        assertThat(json.path("To").path(0).path("Email").asString()).isEqualTo("aynur@gmail.com");
        assertThat(json.path("Subject").asString()).isEqualTo("Subject");
        assertThat(json.path("Text").asString()).isEqualTo("Body 123456");
        assertThat(json.path("HTML").asString()).isEqualTo("<p>Body 123456</p>");
        assertThat(json.path("Tags").path(0).asString()).isEqualTo("sign_in");
    }

    @Test
    void errorIsSendFailureWithoutDetails() throws Exception {
        URI url = serve(400, new AtomicReference<>());
        assertThatThrownBy(() -> new MailpitEmailSender(url, MAPPER).send(MESSAGE))
                .isInstanceOf(EmailSendException.class)
                .hasMessageNotContaining("aynur").hasMessageNotContaining("123456");
    }

    private URI serve(int status, AtomicReference<String> body) throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/api/v1/send", exchange -> {
            body.set(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            exchange.sendResponseHeaders(status, -1);
            exchange.close();
        });
        server.start();
        return URI.create("http://127.0.0.1:" + server.getAddress().getPort() + "/api/v1/send");
    }
}
