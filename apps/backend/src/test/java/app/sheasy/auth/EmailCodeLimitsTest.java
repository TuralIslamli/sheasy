package app.sheasy.auth;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.ErrorResponseContract;
import com.fasterxml.jackson.databind.JsonNode;
import io.micrometer.core.instrument.Counter;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-01 AC «Error Handling»: cooldown, per-address, per-IP, wrong codes, lock, provider failure, metric. */
class EmailCodeLimitsTest extends AuthIntegrationTest {

    @Autowired
    AuthMetrics metrics;

    @Autowired
    app.sheasy.common.crypto.PiiHasher hasher;

    @Test
    void resendWithin60SecondsIsTooEarly() throws Exception {
        String email = newEmail();
        startOk(email, "203.0.113.20");
        clock.advance(Duration.ofSeconds(20));
        MvcResult again = start(email, "203.0.113.20");
        assertRateLimited(again, "OTP_RESEND_TOO_EARLY");
        assertThat(retryAfter(again)).isBetween(1L, 60L);
        assertThat(stub().messagesTo(email)).hasSize(1);
    }

    @Test
    void sixthEmailPerHourAndEleventhPerDayAreSendLimit() throws Exception {
        String email = newEmail();
        for (int i = 0; i < 5; i++) {
            startOk(email, "203.0.113.21");
            clock.advance(Duration.ofSeconds(61));
        }
        assertRateLimited(start(email, "203.0.113.21"), "OTP_SEND_LIMIT");

        clock.advance(Duration.ofMinutes(61));
        for (int i = 0; i < 5; i++) {
            startOk(email, "203.0.113.22");
            clock.advance(Duration.ofSeconds(61));
        }
        clock.advance(Duration.ofMinutes(61));
        MvcResult daily = start(email, "203.0.113.23");
        assertRateLimited(daily, "OTP_SEND_LIMIT");
        assertThat(retryAfter(daily)).isGreaterThan(3600L);
        assertThat(stub().messagesTo(email)).hasSize(10);
    }

    @Test
    void eleventhRequestPerIpPerHourIsRateLimited() throws Exception {
        String ip = "203.0.113.30";
        for (int i = 0; i < 10; i++) {
            startOk(newEmail(), ip);
        }
        assertRateLimited(start(newEmail(), ip), "RATE_LIMITED");
    }

    @Test
    void thirtyFirstRequestPerIpPerDayIsRateLimited() throws Exception {
        String ip = "203.0.113.31";
        for (int batch = 0; batch < 3; batch++) {
            for (int i = 0; i < 10; i++) {
                startOk(newEmail(), ip);
            }
            clock.advance(Duration.ofMinutes(61));
        }
        MvcResult limited = start(newEmail(), ip);
        assertRateLimited(limited, "RATE_LIMITED");
        assertThat(retryAfter(limited)).isGreaterThan(3600L);
    }

    @Test
    void threeWrongCodesLockTheAddress() throws Exception {
        String email = newEmail();
        String challengeId = startOk(email, "203.0.113.40");
        String bad = wrong(lastCode(email));

        JsonNode first = assertError(verify(challengeId, bad), 400, "OTP_INVALID");
        assertThat(first.path("details").path("attemptsLeft").asInt()).isEqualTo(2);
        JsonNode second = assertError(verify(challengeId, bad), 400, "OTP_INVALID");
        assertThat(second.path("details").path("attemptsLeft").asInt()).isEqualTo(1);
        MvcResult third = verify(challengeId, bad);
        assertRateLimited(third, "OTP_ATTEMPTS_EXCEEDED");
        assertThat(third.getResponse().getHeader(HttpHeaders.RETRY_AFTER)).isEqualTo("600");

        clock.advance(Duration.ofSeconds(61));
        assertRateLimited(start(email, "203.0.113.41"), "OTP_ATTEMPTS_EXCEEDED");
        // After the lock ends the address can request a code again; the old challenge stays unusable.
        clock.advance(Duration.ofSeconds(600));
        assertError(verify(challengeId, lastCode(email)), 400, "OTP_EXPIRED");
        startOk(email, "203.0.113.41");
    }

    @Test
    void thirtyWrongCodesPerIpPerHourAreRateLimited() throws Exception {
        String verifyIp = "198.51.100.77";
        for (int i = 0; i < 10; i++) {
            String email = newEmail();
            String challengeId = startOk(email, "203.0.113." + (100 + i));
            String bad = wrong(lastCode(email));
            for (int attempt = 0; attempt < 3; attempt++) {
                int status = verify(challengeId, bad, TERMS, verifyIp).getResponse().getStatus();
                assertThat(status).isIn(400, 429);
            }
        }
        String email = newEmail();
        String challengeId = startOk(email, "203.0.113.120");
        assertRateLimited(verify(challengeId, lastCode(email), TERMS, verifyIp), "RATE_LIMITED");
        // Another IP is not affected.
        assertThat(verify(challengeId, lastCode(email)).getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void providerFailureIs503AndCountsOnlyPerIp() throws Exception {
        String email = newEmail();
        String ip = "203.0.113.50";
        stub().setFailing(true);

        MvcResult failed = start(email, ip);

        assertError(failed, 503, "EMAIL_SEND_FAILED");
        assertThat(redis.keys("otp:ch:*")).isEmpty();
        assertThat(redis.keys("otp:mail:*")).isEmpty();
        assertThat(redis.hasKey("otp:ip:h:" + hasher.hash(ip))).isTrue();
        assertThat(dailyCap.sentToday()).isZero();
        assertError(verify(UUID.randomUUID().toString(), "123456"), 400, "OTP_EXPIRED");

        // No cooldown after a failed send: the next attempt goes out.
        stub().setFailing(false);
        startOk(email, ip);
        assertThat(dailyCap.sentToday()).isEqualTo(1);
    }

    @Test
    void every429IncrementsTheMetricByReason() throws Exception {
        double resend = count("resend_too_early");
        double hourly = count("addr_hourly");

        String email = newEmail();
        startOk(email, "203.0.113.60");
        assertRateLimited(start(email, "203.0.113.60"), "OTP_RESEND_TOO_EARLY");
        for (int i = 0; i < 4; i++) {
            clock.advance(Duration.ofSeconds(61));
            startOk(email, "203.0.113.61");
        }
        clock.advance(Duration.ofSeconds(61));
        assertRateLimited(start(email, "203.0.113.62"), "OTP_SEND_LIMIT");

        assertThat(count("resend_too_early")).isEqualTo(resend + 1);
        assertThat(count("addr_hourly")).isEqualTo(hourly + 1);
        // global_cap is covered in EmailDailyCapTest (needs EMAIL_DAILY_CAP=4).
    }

    private double count(String reason) {
        Counter counter = metrics.registry().find(AuthMetrics.RATE_LIMITED).tag("reason", reason).counter();
        return counter == null ? 0 : counter.count();
    }

    static void assertRateLimited(MvcResult result, String code) throws Exception {
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(429);
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo(code);
        assertThat(retryAfter(result)).isPositive();
    }

    static long retryAfter(MvcResult result) {
        return Long.parseLong(result.getResponse().getHeader(HttpHeaders.RETRY_AFTER));
    }

    static JsonNode assertError(MvcResult result, int status, String code) throws Exception {
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(status);
        JsonNode body = ErrorResponseContract.assertConforms(result.getResponse().getContentAsString(StandardCharsets.UTF_8));
        assertThat(body.path("code").asText()).isEqualTo(code);
        return body;
    }
}
