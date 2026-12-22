package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.support.IntegrationTest;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.UUID;
import java.util.regex.Pattern;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** TECH-44: items of the client and appointment lists per user and hour; one WARN and one metric hit at 10 000. */
@ExtendWith(OutputCaptureExtension.class)
class ListExportSignalTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    ListExportSignal signal;

    UUID user;
    String token;
    UUID client;
    String key;

    @BeforeEach
    void master() {
        user = createUser();
        UUID business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
        key = "rl:export:" + user;
        client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, 'Aysel Məmmədova', '+994501112233')",
                client, business);
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Nigar')", UUID.randomUUID(), business);
        Instant at = LocalDate.now().plusDays(2).atStartOfDay().toInstant(ZoneOffset.UTC);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, starts_at, "
                        + "ends_at, status, source) VALUES (?, ?, ?, 'X', 60, 0, ?, ?, 'scheduled', 'manual')", UUID.randomUUID(), business,
                client, Timestamp.from(at), Timestamp.from(at.plus(Duration.ofHours(1))));
    }

    int send(MockHttpServletRequestBuilder request) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn().getResponse().getStatus();
    }

    double alerts() {
        var counter = signal.registry().find(ListExportSignal.METRIC).counter();
        return counter == null ? 0 : counter.count();
    }

    static int occurrences(CapturedOutput output, String text) {
        return output.getAll().split(Pattern.quote(text), -1).length - 1;
    }

    @Test
    void everyListCountsItsItemsInAnHourWindow() throws Exception {
        assertThat(send(get("/v1/clients"))).isEqualTo(200); // 2 clients
        assertThat(redis.opsForValue().get(key)).isEqualTo("2");
        assertThat(redis.getExpire(key)).isBetween(3500L, 3600L);
        assertThat(send(get("/v1/clients/" + client + "/appointments"))).isEqualTo(200); // 1
        String today = LocalDate.now().toString();
        assertThat(send(get("/v1/appointments").param("from", today).param("to", LocalDate.now().plusDays(5).toString())))
                .isEqualTo(200); // 1
        assertThat(redis.opsForValue().get(key)).isEqualTo("4");
        // An empty page counts nothing.
        assertThat(send(get("/v1/clients").param("page", "5"))).isEqualTo(200);
        assertThat(redis.opsForValue().get(key)).isEqualTo("4");
    }

    @Test
    void oneBelowTheThresholdIsSilent(CapturedOutput output) throws Exception {
        redis.opsForValue().set(key, Integer.toString(ListExportSignal.ITEMS_PER_HOUR - 3), Duration.ofHours(1));
        double before = alerts();
        assertThat(send(get("/v1/clients"))).isEqualTo(200); // 9 999
        assertThat(alerts()).isEqualTo(before);
        assertThat(output.getAll()).doesNotContain("list_export_large");
    }

    @Test
    void reachingTheThresholdSignalsOncePerWindowWithoutClientData(CapturedOutput output) throws Exception {
        redis.opsForValue().set(key, Integer.toString(ListExportSignal.ITEMS_PER_HOUR - 2), Duration.ofHours(1));
        double before = alerts();
        assertThat(send(get("/v1/clients"))).isEqualTo(200); // exactly 10 000
        assertThat(send(get("/v1/clients"))).isEqualTo(200); // over it: no second signal, the response is not changed
        assertThat(alerts()).isEqualTo(before + 1);
        assertThat(occurrences(output, "list_export_large userId=" + user + " items=10000")).isEqualTo(1);
        assertThat(output.getAll()).doesNotContain("Aysel", "501112233", token);
    }
}
