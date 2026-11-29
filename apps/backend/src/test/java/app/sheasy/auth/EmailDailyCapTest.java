package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertRateLimited;
import static app.sheasy.auth.EmailCodeLimitsTest.retryAfter;
import static org.assertj.core.api.Assertions.assertThat;

import io.micrometer.core.instrument.Counter;
import java.time.Duration;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-01 rules 7–8 with {@code EMAIL_DAILY_CAP=4}: global cap, alerts, runtime override without restart. */
@TestPropertySource(properties = "EMAIL_DAILY_CAP=4")
@ExtendWith(OutputCaptureExtension.class)
class EmailDailyCapTest extends AuthIntegrationTest {

    private static final ZoneId BAKU = ZoneId.of("Asia/Baku");

    @Autowired
    AuthMetrics metrics;

    @BeforeEach
    void middayInBaku() {
        // Far from local midnight, so "61 s later" never moves to the next day's counter.
        clock.startAt(LocalDate.now(BAKU).atTime(LocalTime.NOON).atZone(BAKU).toInstant());
    }

    @Test
    void fifthEmailOfTheDayIsRateLimitedUntilLocalMidnight() throws Exception {
        sendFour();
        double globalCap = count("global_cap");
        String fifth = newEmail();

        MvcResult limited = start(fifth, "203.0.114.9");

        assertRateLimited(limited, "RATE_LIMITED");
        long expected = dailyCap.secondsUntilLocalMidnight();
        assertThat(retryAfter(limited)).isBetween(expected - 2, expected + 2);
        assertThat(expected).isBetween(11 * 3600L, 12 * 3600L + 60);
        assertThat(stub().messagesTo(fifth)).isEmpty();
        assertThat(count("global_cap")).isEqualTo(globalCap + 1);
    }

    @Test
    void alertsAt50And100PercentOncePerDay(CapturedOutput output) throws Exception {
        startOk(newEmail(), "203.0.114.1");
        assertThat(occurrences(output, "email_daily_cap level=50")).isZero();
        startOk(newEmail(), "203.0.114.2");
        assertThat(occurrences(output, "email_daily_cap level=50")).isEqualTo(1);
        startOk(newEmail(), "203.0.114.3");
        assertThat(occurrences(output, "email_daily_cap level=100")).isZero();
        startOk(newEmail(), "203.0.114.4");
        assertThat(occurrences(output, "email_daily_cap level=100")).isEqualTo(1);

        start(newEmail(), "203.0.114.5");
        start(newEmail(), "203.0.114.6");
        assertThat(occurrences(output, "email_daily_cap level=50")).isEqualTo(1);
        assertThat(occurrences(output, "email_daily_cap level=100")).isEqualTo(1);
        assertThat(output.getOut()).contains("\"level\":\"WARN\"").contains("\"level\":\"ERROR\"");
    }

    @Test
    void capCanBeRaisedAndRestoredWithoutRestart() throws Exception {
        sendFour();
        assertRateLimited(start(newEmail(), "203.0.114.10"), "RATE_LIMITED");

        redis.opsForValue().set(EmailDailyCap.OVERRIDE_KEY, "10");
        clock.advance(Duration.ofSeconds(61));
        startOk(newEmail(), "203.0.114.11");

        redis.delete(EmailDailyCap.OVERRIDE_KEY);
        clock.advance(Duration.ofSeconds(61));
        assertRateLimited(start(newEmail(), "203.0.114.12"), "RATE_LIMITED");
    }

    @Test
    void invalidOverrideFallsBackToConfiguredCap() throws Exception {
        sendFour();
        for (String invalid : new String[] {"abc", "0", "100001", "-5"}) {
            redis.opsForValue().set(EmailDailyCap.OVERRIDE_KEY, invalid);
            dailyCap.invalidateCache();
            assertThat(dailyCap.effectiveCap()).as(invalid).isEqualTo(4);
        }
        redis.opsForValue().set(EmailDailyCap.OVERRIDE_KEY, "100000");
        dailyCap.invalidateCache();
        assertThat(dailyCap.effectiveCap()).isEqualTo(100000);
    }

    private void sendFour() throws Exception {
        for (int i = 1; i <= 4; i++) {
            startOk(newEmail(), "203.0.114." + (20 + i));
        }
    }

    private double count(String reason) {
        Counter counter = metrics.registry().find(AuthMetrics.RATE_LIMITED).tag("reason", reason).counter();
        return counter == null ? 0 : counter.count();
    }

    private static int occurrences(CapturedOutput output, String text) {
        String all = output.getOut();
        int count = 0;
        for (int i = all.indexOf(text); i >= 0; i = all.indexOf(text, i + 1)) {
            count++;
        }
        return count;
    }
}
