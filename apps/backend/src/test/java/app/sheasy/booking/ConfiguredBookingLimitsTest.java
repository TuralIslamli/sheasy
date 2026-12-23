package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.SheasyApplication;
import app.sheasy.support.TestInfra;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MvcResult;

/** TECH-137: the enforced booking limits come from the environment; values differ from the defaults. */
@ExtendWith(OutputCaptureExtension.class)
@TestPropertySource(properties = {"BOOKING_IP_MASTER_DAILY=4", "BOOKING_IP_HOURLY=11", "BOOKING_IP_DAILY=13",
        "BOOKING_PHONE_MASTER_FUTURE=1", "BOOKING_PHONE_DAILY=3", "BOOKING_DEVICE_DAILY=4", "BOOKING_MASTER_DAILY=5"})
// Cached contexts keep their DB pools: one more reaches the 100 connections of the test PostgreSQL.
@DirtiesContext
class ConfiguredBookingLimitsTest extends BookingTestBase {

    @Autowired
    StringRedisTemplate redis;

    @Test
    void l7FromEnvironment(CapturedOutput output) throws Exception {
        Master m = master();
        String ip = randomIp();
        for (String time : List.of("10:00", "11:00", "12:00", "13:00")) {
            created(book(m.slug(), body(m, "2026-12-02T" + time), uniqueKey(), uniqueKey(), ip));
        }
        limited(book(m.slug(), body(m, "2026-12-02T14:00"), uniqueKey(), uniqueKey(), ip), "L7", output);
    }

    @Test
    void l4HourlyAndDailyFromEnvironment(CapturedOutput output) throws Exception {
        Master m = master();
        String ip = randomIp();
        for (int i = 0; i < 11; i++) {
            honeypot(m, ip);
        }
        for (int i = 0; i < 3; i++) {
            limited(book(m.slug(), body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), ip), "L4", output);
        }

        // A new hour: the 3 refused attempts did not spend the daily window, so 2 of 13 are left.
        redis.delete("rl:public:post:" + hasher.hash(ip) + ":h");
        honeypot(m, ip);
        honeypot(m, ip);
        limited(book(m.slug(), body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), ip), "L4", output);
    }

    @Test
    void l1L2L3AndL5FromEnvironment(CapturedOutput output) throws Exception {
        Master m = master();
        String phone = phone();
        created(book(m, body(m, "2026-12-02T10:00", "Aysel", phone)));
        limited(book(m, body(m, "2026-12-02T11:00", "Aysel", phone)), "L1", output);
        for (int i = 0; i < 2; i++) {
            Master other = master();
            created(book(other, body(other, WEDNESDAY_10, "Aysel", phone)));
        }
        Master fourth = master();
        limited(book(fourth, body(fourth, WEDNESDAY_10, "Aysel", phone)), "L2", output);

        String device = uniqueKey();
        for (int i = 0; i < 4; i++) {
            Master other = master();
            created(book(other.slug(), body(other, WEDNESDAY_10), uniqueKey(), device, randomIp()));
        }
        limited(book(fourth.slug(), body(fourth, WEDNESDAY_10), uniqueKey(), device, randomIp()), "L3", output);

        for (String time : List.of("11:00", "12:00", "13:00", "14:00")) {
            created(book(m, body(m, "2026-12-02T" + time)));
        }
        limited(book(m, body(m, "2026-12-02T15:00")), "L5", output);
    }

    @ParameterizedTest
    @CsvSource({"BOOKING_PHONE_MASTER_FUTURE,0", "BOOKING_PHONE_DAILY,-1", "BOOKING_DEVICE_DAILY,abc", "BOOKING_IP_HOURLY,0",
            "BOOKING_IP_DAILY,-1", "BOOKING_MASTER_DAILY,1.5", "BOOKING_IP_MASTER_DAILY,''"})
    void invalidLimitFailsStartupNamingTheVariable(String variable, String value) {
        assertStartupFails(variable, value, variable + " must be an integer >= 1");
    }

    @Test
    void networkLimitNotLowerThanTheMasterLimitFailsStartup() {
        assertStartupFails("BOOKING_IP_MASTER_DAILY", "20", "BOOKING_IP_MASTER_DAILY must be lower than BOOKING_MASTER_DAILY");
    }

    private static void assertStartupFails(String variable, String value, String message) {
        Map<String, Object> config = new HashMap<>();
        config.put("server.port", "0");
        config.put("DB_URL", TestInfra.dbUrl());
        config.put("DB_USER", TestInfra.dbUser());
        config.put("DB_PASSWORD", TestInfra.dbPassword());
        config.put("REDIS_URL", TestInfra.redisUrl());
        config.put(variable, value);
        assertThatThrownBy(() -> new SpringApplicationBuilder(SheasyApplication.class).profiles("test").properties(config)
                .run().close())
                .hasStackTraceContaining(message);
    }

    private void honeypot(Master m, String ip) throws Exception {
        Map<String, Object> body = body(m, WEDNESDAY_10);
        body.put("website", "x");
        error(book(m.slug(), body, uniqueKey(), uniqueKey(), ip), 422, "BOOKING_REJECTED");
    }

    private static void limited(MvcResult result, String limit, CapturedOutput output) throws Exception {
        error(result, 429, "BOOKING_LIMIT_REACHED");
        assertThat(output.getAll()).contains("booking_limit limit=" + limit + " ");
    }
}
