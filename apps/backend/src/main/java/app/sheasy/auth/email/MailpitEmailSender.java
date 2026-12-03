package app.sheasy.auth.email;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.ObjectMapper;

/**
 * Local acceptance mailbox (D-72): profile {@code dev,mailpit} sends every email to Mailpit from
 * infra/docker-compose.dev.yml, where it is read in a browser at http://localhost:8025. The URL is fixed to the loopback
 * address, so the profile cannot send anywhere else; RequiredConfigGuard refuses it outside {@code dev}. Nothing about the
 * message is logged. Timeout 5 s, no retry, like the other senders.
 */
public class MailpitEmailSender implements EmailSender {

    static final String PROFILE = "mailpit";
    static final URI URL = URI.create("http://127.0.0.1:8025/api/v1/send");

    private final URI url;
    private final ObjectMapper objectMapper;
    private final HttpClient client;

    MailpitEmailSender(URI url, ObjectMapper objectMapper) {
        this.url = url;
        this.objectMapper = objectMapper;
        this.client = HttpClient.newBuilder().connectTimeout(HttpEmailSender.TIMEOUT)
                .followRedirects(HttpClient.Redirect.NEVER).build();
    }

    @Override
    public void send(EmailMessage message) {
        // Mailpit send API body: https://mailpit.axllent.org/docs/api-v1/ (SendRequest).
        Map<String, Object> body = Map.of(
                "From", Map.of("Name", "Sheasy", "Email", "no-reply@sheasy.az"),
                "To", List.of(Map.of("Email", message.to())),
                "Subject", message.subject(),
                "Text", message.textBody(),
                "HTML", message.htmlBody(),
                "Tags", List.of(message.tag()));
        HttpRequest request = HttpRequest.newBuilder(url)
                .timeout(HttpEmailSender.TIMEOUT)
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(body)))
                .build();
        int status;
        try {
            status = client.send(request, HttpResponse.BodyHandlers.discarding()).statusCode();
        } catch (IOException e) {
            throw new EmailSendException("Mailpit unreachable: start infra/docker-compose.dev.yml");
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new EmailSendException("Interrupted while sending email");
        }
        if (status < 200 || status > 299) {
            throw new EmailSendException("Mailpit rejected the email with HTTP " + status);
        }
    }
}
