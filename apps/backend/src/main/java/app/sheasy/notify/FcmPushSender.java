package app.sheasy.notify;

import io.jsonwebtoken.Jwts;
import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.PrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.Map;
import java.util.regex.Pattern;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.node.MissingNode;

/**
 * FCM HTTP v1 {@code messages:send} (push-matrix). OAuth access token from the service account key (JWT bearer grant,
 * RS256), cached until 1 min before expiry. Each HTTP call: 5 s. Neither the token, the key, the message nor the
 * response body is logged; only the FCM error code leaves this class.
 */
class FcmPushSender implements PushSender {

    static final Duration TIMEOUT = Duration.ofSeconds(5);
    static final String SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
    private static final Pattern PROJECT_ID = Pattern.compile("^[a-z][a-z0-9-]{4,61}$");
    private static final Pattern ERROR_CODE = Pattern.compile("^[A-Z_]{1,40}$");

    private final String clientEmail;
    private final PrivateKey key;
    private final URI tokenUrl;
    private final URI sendUrl;
    private final ObjectMapper mapper;
    private final Clock clock;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(TIMEOUT).followRedirects(HttpClient.Redirect.NEVER).build();
    private String accessToken;
    private Instant accessTokenExpiresAt = Instant.MIN;

    FcmPushSender(String credentials, URI tokenUrl, URI fcmUrl, ObjectMapper mapper, Clock clock) {
        String projectId;
        try {
            JsonNode json = mapper.readTree(credentials);
            projectId = json.path("project_id").asString("");
            clientEmail = json.path("client_email").asString("");
            String pem = json.path("private_key").asString("").replaceAll("-----(BEGIN|END) PRIVATE KEY-----", "");
            key = KeyFactory.getInstance("RSA").generatePrivate(new PKCS8EncodedKeySpec(Base64.getMimeDecoder().decode(pem)));
        } catch (Exception e) {
            throw invalidCredentials(); // no cause: its message could quote the key
        }
        if (!PROJECT_ID.matcher(projectId).matches() || clientEmail.isBlank()) {
            throw invalidCredentials();
        }
        this.tokenUrl = tokenUrl;
        this.sendUrl = fcmUrl.resolve("/v1/projects/" + projectId + "/messages:send");
        this.mapper = mapper;
        this.clock = clock;
    }

    private static IllegalStateException invalidCredentials() {
        return new IllegalStateException("FCM_CREDENTIALS must be a Firebase service account JSON key "
                + "(project_id, client_email, private_key)");
    }

    @Override
    public Result send(PushMessage message) {
        HttpResponse<String> response;
        try {
            response = post(sendUrl, "application/json", "Bearer " + accessToken(), mapper.writeValueAsString(body(message)));
        } catch (OAuthFailed e) {
            // Leyla F-4: a revoked or rotated key (4xx) is not «Google unreachable» and does not heal by retrying.
            return new Result(e.status >= 500 ? Outcome.RETRY : Outcome.FAILED, "OAUTH_FAILED");
        } catch (HttpTimeoutException e) {
            return new Result(Outcome.RETRY, "TIMEOUT");
        } catch (IOException | RuntimeException e) {
            return new Result(Outcome.RETRY, "UNREACHABLE");
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return new Result(Outcome.FAILED, "INTERRUPTED");
        }
        int status = response.statusCode();
        if (status / 100 == 2) {
            return new Result(Outcome.SENT, "OK");
        }
        JsonNode error = errorOf(response.body());
        String code = errorCode(error, status);
        // Leyla F-1: INVALID_ARGUMENT also means a bug in our payload; only a violation on the token removes the device.
        if (code.equals("UNREGISTERED") || (code.equals("INVALID_ARGUMENT") && tokenViolation(error))) {
            return new Result(Outcome.INVALID_TOKEN, code);
        }
        if (code.equals("THIRD_PARTY_AUTH_ERROR")) {
            return new Result(Outcome.FAILED, code); // APNs key missing in Firebase (also 401): our OAuth token is fine
        }
        if (status == 401) {
            dropAccessToken(); // expired or revoked: fetch a new one on the retry
            return new Result(Outcome.RETRY, code);
        }
        boolean retry = status >= 500 || code.equals("UNAVAILABLE") || code.equals("INTERNAL");
        return new Result(retry ? Outcome.RETRY : Outcome.FAILED, code);
    }

    private static Map<String, Object> body(PushMessage m) {
        return Map.of("message", Map.of(
                "token", m.token(),
                "notification", Map.of("title", m.title(), "body", m.body()),
                "data", Map.of("type", "booking.created", "appointmentId", m.appointmentId().toString()),
                "android", Map.of("priority", "high", "ttl", "86400s",
                        "notification", Map.of("channel_id", "bookings", "visibility", "PRIVATE")),
                "apns", Map.of(
                        "headers", Map.of("apns-priority", "10", "apns-expiration", String.valueOf(m.expiresAt().getEpochSecond())),
                        "payload", Map.of("aps", Map.of("sound", "default")))));
    }

    /** The {@code error} object of an FCM answer; a missing node when the body is not JSON. */
    private JsonNode errorOf(String body) {
        try {
            return mapper.readTree(body).path("error");
        } catch (RuntimeException e) {
            return MissingNode.getInstance();
        }
    }

    /** FcmError detail code, else the status of the error, else {@code HTTP_<status>}; only values that look like a code. */
    private static String errorCode(JsonNode error, int status) {
        for (JsonNode detail : error.path("details")) {
            String code = detail.path("errorCode").asString("");
            if (detail.path("@type").asString("").endsWith("FcmError") && ERROR_CODE.matcher(code).matches()) {
                return code;
            }
        }
        String code = error.path("status").asString("");
        return ERROR_CODE.matcher(code).matches() ? code : "HTTP_" + status;
    }

    /** A {@code google.rpc.BadRequest} detail names {@code message.token} as the invalid field. */
    private static boolean tokenViolation(JsonNode error) {
        for (JsonNode detail : error.path("details")) {
            if (detail.path("@type").asString("").endsWith("google.rpc.BadRequest")) {
                for (JsonNode violation : detail.path("fieldViolations")) {
                    if ("message.token".equals(violation.path("field").asString(""))) {
                        return true;
                    }
                }
            }
        }
        return false;
    }

    private synchronized String accessToken() throws IOException, InterruptedException {
        Instant now = clock.instant();
        if (accessToken != null && now.isBefore(accessTokenExpiresAt)) {
            return accessToken;
        }
        String assertion = Jwts.builder().issuer(clientEmail).audience().add(tokenUrl.toString()).and()
                .claim("scope", SCOPE).issuedAt(Date.from(now)).expiration(Date.from(now.plusSeconds(3600)))
                .signWith(key, Jwts.SIG.RS256).compact();
        String form = "grant_type=" + URLEncoder.encode("urn:ietf:params:oauth:grant-type:jwt-bearer", StandardCharsets.UTF_8)
                + "&assertion=" + assertion;
        HttpResponse<String> response = post(tokenUrl, "application/x-www-form-urlencoded", null, form);
        if (response.statusCode() / 100 != 2) {
            throw new OAuthFailed(response.statusCode()); // the body is not used: it may echo the assertion
        }
        JsonNode json = mapper.readTree(response.body());
        String token = json.path("access_token").asString("");
        if (token.isBlank()) {
            throw new OAuthFailed(response.statusCode());
        }
        accessToken = token;
        accessTokenExpiresAt = now.plusSeconds(json.path("expires_in").asLong(3600)).minusSeconds(60);
        return accessToken;
    }

    private synchronized void dropAccessToken() {
        accessToken = null;
    }

    private HttpResponse<String> post(URI url, String contentType, String authorization, String body)
            throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(url).timeout(TIMEOUT).header("Content-Type", contentType)
                .POST(HttpRequest.BodyPublishers.ofString(body));
        if (authorization != null) {
            request.header("Authorization", authorization);
        }
        return http.send(request.build(), HttpResponse.BodyHandlers.ofString());
    }

    /** The token endpoint refused the assertion; carries the HTTP status only. */
    private static final class OAuthFailed extends IOException {

        private final int status;

        OAuthFailed(int status) {
            super("token endpoint status " + status);
            this.status = status;
        }
    }
}
