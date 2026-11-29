package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertRateLimited;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.SheasyApplication;
import app.sheasy.support.TestInfra;
import java.time.Duration;
import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.test.context.TestPropertySource;

/** AUTH-01 rule 19a: limits come from configuration (environment) and invalid values fail startup naming the key. */
@TestPropertySource(properties = "OTP_ADDR_HOURLY=2")
class ConfiguredLimitsTest extends AuthIntegrationTest {

    @Autowired
    AuthLimits limits;

    @Test
    void addressHourlyLimitIsReadFromEnvironment() throws Exception {
        assertThat(limits.addrHourly()).isEqualTo(2);
        String email = newEmail();
        startOk(email, "203.0.115.1");
        clock.advance(Duration.ofSeconds(61));
        startOk(email, "203.0.115.1");
        clock.advance(Duration.ofSeconds(61));
        assertRateLimited(start(email, "203.0.115.1"), "OTP_SEND_LIMIT");
    }

    @Test
    void defaultsMatchTheSpec() {
        assertThat(AuthLimits.KEYS).containsOnlyKeys("OTP_ADDR_HOURLY", "OTP_ADDR_DAILY", "OTP_IP_HOURLY", "OTP_IP_DAILY",
                "OTP_VERIFY_IP_HOURLY", "OTP_USER_DAILY", "SOCIAL_IP_15MIN", "EMAIL_DAILY_CAP");
        assertThat(limits.addrDaily()).isEqualTo(10);
        assertThat(limits.ipHourly()).isEqualTo(10);
        assertThat(limits.ipDaily()).isEqualTo(30);
        assertThat(limits.verifyIpHourly()).isEqualTo(30);
        assertThat(limits.userDaily()).isEqualTo(5);
        assertThat(limits.socialIp15Min()).isEqualTo(20);
        assertThat(limits.emailDailyCap()).isEqualTo(500);
    }

    @ParameterizedTest
    @ValueSource(strings = {"0", "abc", "-1", "1.5", ""})
    void invalidLimitFailsStartupNamingTheKey(String value) {
        Map<String, Object> config = new HashMap<>();
        config.put("server.port", "0");
        // Default properties resolve the ${...} placeholders of application.yml (like environment variables).
        config.put("DB_URL", TestInfra.dbUrl());
        config.put("DB_USER", TestInfra.dbUser());
        config.put("DB_PASSWORD", TestInfra.dbPassword());
        config.put("REDIS_URL", TestInfra.redisUrl());
        config.put("OTP_IP_DAILY", value);
        assertThatThrownBy(() -> new SpringApplicationBuilder(SheasyApplication.class).profiles("test").properties(config)
                .run().close())
                .hasStackTraceContaining("OTP_IP_DAILY must be an integer >= 1");
    }
}
