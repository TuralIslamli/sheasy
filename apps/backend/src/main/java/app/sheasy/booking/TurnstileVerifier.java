package app.sheasy.booking;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.SafeThrowable;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import tools.jackson.databind.ObjectMapper;

/**
 * Cloudflare Turnstile siteverify (BOOKING-02 rule 7, D-48), off unless {@code BOOKING_CAPTCHA_ENABLED=true}. Fail
 * closed: a missing token, {@code success=false}, a timeout (3 s) or any error is {@code 400 CAPTCHA_INVALID}. The
 * client IP is not sent; the token and the secret are never logged.
 */
@Component
class TurnstileVerifier {

    static final Duration TIMEOUT = Duration.ofSeconds(3);
    private static final Logger log = LoggerFactory.getLogger(TurnstileVerifier.class);

    private final boolean enabled;
    private final String secret;
    private final URI url;
    private final ObjectMapper mapper;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(TIMEOUT).build();

    TurnstileVerifier(@Value("${sheasy.booking.captcha-enabled}") boolean enabled,
                      @Value("${sheasy.booking.turnstile-secret-key:}") String secret,
                      @Value("${sheasy.booking.turnstile-url:https://challenges.cloudflare.com/turnstile/v0/siteverify}") URI url,
                      ObjectMapper mapper) {
        if (enabled && secret.isBlank()) {
            throw new IllegalStateException("TURNSTILE_SECRET_KEY is required when BOOKING_CAPTCHA_ENABLED=true");
        }
        this.enabled = enabled;
        this.secret = secret;
        this.url = url;
        this.mapper = mapper;
    }

    /** @throws ApiException {@code 400 CAPTCHA_INVALID} */
    void verify(String token) {
        if (!enabled) {
            return;
        }
        if (token == null || token.isBlank()) {
            throw invalid();
        }
        String form = "secret=" + URLEncoder.encode(secret, StandardCharsets.UTF_8)
                + "&response=" + URLEncoder.encode(token, StandardCharsets.UTF_8);
        HttpRequest request = HttpRequest.newBuilder(url).timeout(TIMEOUT)
                .header("Content-Type", "application/x-www-form-urlencoded")
                .POST(HttpRequest.BodyPublishers.ofString(form)).build();
        boolean success;
        try {
            // The whole call, connect included, is bounded by 3 s.
            HttpResponse<String> response = http.sendAsync(request, HttpResponse.BodyHandlers.ofString())
                    .get(TIMEOUT.toMillis(), TimeUnit.MILLISECONDS);
            if (response.statusCode() / 100 != 2) {
                throw new IllegalStateException("siteverify status " + response.statusCode());
            }
            success = mapper.readTree(response.body()).path("success").asBoolean(false);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            log.warn("captcha_verify_error");
            throw invalid();
        } catch (Exception e) {
            log.warn("captcha_verify_error {}", SafeThrowable.describe(e));
            throw invalid();
        }
        if (!success) {
            throw invalid();
        }
    }

    private static ApiException invalid() {
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CAPTCHA_INVALID, "Captcha is invalid");
    }
}
