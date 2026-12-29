package app.sheasy.supporttools;

import app.sheasy.security.JwtService;
import app.sheasy.support.TestClock;
import app.sheasy.support.TestEndpoints;
import app.sheasy.support.TestInfra;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.UncheckedIOException;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mockito;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.context.annotation.Import;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Real Tomcat with the API port and the support port (both random) — one shared context for all support-port tests.
 * Requests go through a raw socket (HTTP/1.0), so the test controls {@code Host} exactly as a browser or curl would.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"sheasy.support.enabled=true", "sheasy.support.port=0"})
@ActiveProfiles("test")
@Import(TestEndpoints.class)
@ExtendWith(OutputCaptureExtension.class)
abstract class SupportPortTestBase {

    static final String TICKET = "2027-001";
    static final JsonMapper JSON = JsonMapper.builder().build();

    @DynamicPropertySource
    static void infra(DynamicPropertyRegistry registry) {
        TestInfra.register(registry);
    }

    @Value("${local.server.port}")
    int apiPort;

    @Autowired
    SupportPort supportPort;

    @Autowired
    JdbcTemplate jdbc;

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    TestClock clock;

    @Autowired
    TransactionTemplate transactions;

    @MockitoSpyBean
    SupportSessionService supportSessions;

    @MockitoSpyBean
    JwtService jwtService;

    @BeforeEach
    void resetSupportState() {
        clock.reset();
        Set<String> keys = redis.keys("sup:rl:*");
        if (keys != null && !keys.isEmpty()) {
            redis.delete(keys);
        }
        Mockito.clearInvocations(supportSessions, jwtService);
    }

    int port() {
        return supportPort.localPort();
    }

    /** Support request with valid actor {@code tural}, ticket and loopback {@code Host}. */
    Http support(String path, String body) {
        return support("tural", path, body);
    }

    Http support(String actor, String path, String body) {
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("X-Support-Actor", actor);
        headers.put("X-Support-Ticket", TICKET);
        return post(port(), path, headers, body);
    }

    static Http post(int port, String path, Map<String, String> headers, String body) {
        Map<String, String> all = new LinkedHashMap<>();
        all.put("Host", "127.0.0.1:" + port);
        all.put("Content-Type", "application/json");
        all.putAll(headers);
        return raw(port, "POST", path, all, body);
    }

    static String revokePath(UUID user) {
        return "/internal/support/v1/accounts/" + user + "/revoke-sessions";
    }

    /** One HTTP/1.0 exchange (no chunked response, connection closed by the server). */
    static Http raw(int port, String method, String path, Map<String, String> headers, String body) {
        byte[] content = body == null ? new byte[0] : body.getBytes(StandardCharsets.UTF_8);
        StringBuilder request = new StringBuilder(method).append(' ').append(path).append(" HTTP/1.0\r\n");
        headers.forEach((name, value) -> request.append(name).append(": ").append(value).append("\r\n"));
        if (body != null) {
            request.append("Content-Length: ").append(content.length).append("\r\n");
        }
        request.append("\r\n");
        try (Socket socket = new Socket("127.0.0.1", port)) {
            socket.setSoTimeout(15_000);
            OutputStream out = socket.getOutputStream();
            out.write(request.toString().getBytes(StandardCharsets.ISO_8859_1));
            out.write(content);
            out.flush();
            InputStream in = socket.getInputStream();
            ByteArrayOutputStream response = new ByteArrayOutputStream();
            in.transferTo(response);
            return Http.parse(response.toString(StandardCharsets.UTF_8));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    UUID createUser() {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO users (id, email, email_verified_at, tokens_valid_after, terms_accepted_at, "
                + "terms_version, privacy_policy_version) VALUES (?, ?, now(), now() - interval '1 hour', now(), "
                + "'2026-12-01', '2026-12-01')", id, email(id));
        return id;
    }

    /** User with a business (owner), so {@code GET /v1/me} answers {@code 200} (BusinessContext). */
    UUID createMaster() {
        UUID user = createUser();
        UUID business = UUID.randomUUID();
        String slug = "usta-" + business.toString().substring(0, 8);
        transactions.executeWithoutResult(status -> {
            jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'random')", slug, business);
            jdbc.update("INSERT INTO businesses (id, slug) VALUES (?, ?)", business, slug);
            jdbc.update("INSERT INTO business_members (business_id, user_id, role) VALUES (?, ?, 'owner')", business, user);
        });
        return user;
    }

    static String email(UUID user) {
        return "u" + user.toString().replace("-", "") + "@example.com";
    }

    void addDevice(UUID user) {
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (?, ?, ?, 'ios')", UUID.randomUUID(),
                user, "fcm-" + UUID.randomUUID() + "-xxxxxxxxxxxxxxxxxxxx");
    }

    int auditRows(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM support_actions WHERE user_id = ?", Integer.class, user);
    }

    int allAuditRows() {
        return jdbc.queryForObject("SELECT count(*) FROM support_actions", Integer.class);
    }

    record Http(int status, Map<String, String> headers, String body) {

        static Http parse(String response) {
            int split = response.indexOf("\r\n\r\n");
            String[] head = response.substring(0, split).split("\r\n");
            Map<String, String> headers = new LinkedHashMap<>();
            for (int i = 1; i < head.length; i++) {
                int colon = head[i].indexOf(':');
                headers.put(head[i].substring(0, colon).trim().toLowerCase(), head[i].substring(colon + 1).trim());
            }
            return new Http(Integer.parseInt(head[0].split(" ")[1]), headers, response.substring(split + 4));
        }

        JsonNode json() {
            return JSON.readTree(body);
        }

        String code() {
            return json().path("code").asText();
        }

        /** {@code details.fields[]} as {@code field → code}. */
        Map<String, String> fields() {
            Map<String, String> fields = new LinkedHashMap<>();
            json().path("details").path("fields").forEach(f -> fields.put(f.path("field").asText(), f.path("code").asText()));
            return fields;
        }
    }
}
