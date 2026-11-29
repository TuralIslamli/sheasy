package app.sheasy.auth.email;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.Map;
import tools.jackson.databind.ObjectMapper;

/**
 * Production adapter skeleton (AUTH-01 scope, F-3): {@code POST EMAIL_HTTP_URL} with a JSON body
 * {@code {from, to, subject, text, html, tag}} and {@code Authorization: Bearer EMAIL_PROVIDER_API_KEY}; a 2xx answer means
 * the provider accepted the email. The request format is generic: when Qabil picks the provider (R1-06) the body and
 * headers are adapted to its API in a follow-up PR. Timeout 5 s, no retry; no response body is read or logged.
 */
public class HttpEmailSender implements EmailSender {

    static final Duration TIMEOUT = Duration.ofSeconds(5);

    private final URI url;
    private final String apiKey;
    private final String from;
    private final Duration timeout;
    private final ObjectMapper objectMapper;
    private final HttpClient client;

    public HttpEmailSender(URI url, String apiKey, String from, ObjectMapper objectMapper) {
        this(url, apiKey, from, objectMapper, TIMEOUT);
    }

    HttpEmailSender(URI url, String apiKey, String from, ObjectMapper objectMapper, Duration timeout) {
        this.url = url;
        this.apiKey = apiKey;
        this.from = from;
        this.timeout = timeout;
        this.objectMapper = objectMapper;
        this.client = HttpClient.newBuilder().connectTimeout(timeout).followRedirects(HttpClient.Redirect.NEVER).build();
    }

    @Override
    public void send(EmailMessage message) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("from", from);
        body.put("to", message.to());
        body.put("subject", message.subject());
        body.put("text", message.textBody());
        body.put("html", message.htmlBody());
        body.put("tag", message.tag());
        HttpRequest request = HttpRequest.newBuilder(url)
                .timeout(timeout)
                .header("Content-Type", "application/json")
                .header("Authorization", "Bearer " + apiKey)
                .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(body)))
                .build();
        int status;
        try {
            status = client.send(request, HttpResponse.BodyHandlers.discarding()).statusCode();
        } catch (IOException e) {
            // Includes HttpTimeoutException. The exception message is not used (may contain the URL).
            throw new EmailSendException("Email provider unreachable or timed out");
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new EmailSendException("Interrupted while sending email");
        }
        if (status < 200 || status > 299) {
            throw new EmailSendException("Email provider rejected the email with HTTP " + status);
        }
    }
}
