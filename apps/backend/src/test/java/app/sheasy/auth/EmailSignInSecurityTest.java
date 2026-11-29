package app.sheasy.auth;

import static app.sheasy.auth.EmailCodeLimitsTest.assertRateLimited;
import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import io.micrometer.core.instrument.Meter;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.connection.DataType;
import org.springframework.data.redis.core.ZSetOperations;
import org.springframework.test.web.servlet.MvcResult;

/** AUTH-01 AC «Security». */
@ExtendWith(OutputCaptureExtension.class)
class EmailSignInSecurityTest extends AuthIntegrationTest {

    @Autowired
    AuthMetrics metrics;

    @Test
    void codeAndRawEmailAreInNoLogRedisValueOrResponse(CapturedOutput output) throws Exception {
        String email = "aynur." + UUID.randomUUID().toString().substring(0, 8) + "@gmail.com";
        MvcResult started = start(email, "203.0.118.1");
        String challengeId = json(started).path("challengeId").asText();
        String code = lastCode(email);
        Pattern codePattern = Pattern.compile("(?<![0-9])" + code + "(?![0-9])");

        // Redis right after start: challenge, counters, cooldown.
        String redisDump = dumpRedis();
        assertThat(redisDump).doesNotContain(email).doesNotContain("aynur.");
        assertThat(codePattern.matcher(redisDump).find()).as("code in Redis").isFalse();

        MvcResult verified = verify(challengeId, code);
        assertThat(verified.getResponse().getStatus()).isEqualTo(200);

        String responses = started.getResponse().getContentAsString(StandardCharsets.UTF_8)
                + verified.getResponse().getContentAsString(StandardCharsets.UTF_8);
        assertThat(codePattern.matcher(responses).find()).as("code in a response").isFalse();
        assertThat(responses).doesNotContain(email);

        String logs = output.getAll();
        assertThat(codePattern.matcher(logs).find()).as("code in logs").isFalse();
        assertThat(logs).doesNotContain(email).doesNotContain("aynur.").contains("a***@gmail.com");
        String afterVerify = dumpRedis();
        assertThat(afterVerify).doesNotContain(email);
        assertThat(codePattern.matcher(afterVerify).find()).isFalse();
    }

    @Test
    void startAnswersTheSameForExistingAndNewAddresses() throws Exception {
        List<String> existing = new ArrayList<>();
        for (int i = 0; i < 50; i++) {
            String email = newEmail();
            createUserWithEmail(email);
            existing.add(email);
        }
        // Warm-up (JIT, connection pools) outside the measurement.
        for (int i = 0; i < 10; i++) {
            start(newEmail(), "198.18.1." + i);
        }

        List<Long> existingNanos = new ArrayList<>();
        List<Long> newNanos = new ArrayList<>();
        JsonNode existingBody = null;
        JsonNode newBody = null;
        for (int i = 0; i < 50; i++) {
            long t0 = System.nanoTime();
            MvcResult a = start(existing.get(i), "198.18.2." + i);
            existingNanos.add(System.nanoTime() - t0);
            long t1 = System.nanoTime();
            MvcResult b = start(newEmail(), "198.18.3." + i);
            newNanos.add(System.nanoTime() - t1);
            assertThat(a.getResponse().getStatus()).isEqualTo(b.getResponse().getStatus()).isEqualTo(202);
            existingBody = json(a);
            newBody = json(b);
        }
        assertThat(withoutChallengeId(existingBody)).isEqualTo(withoutChallengeId(newBody));
        assertThat(Math.abs(median(existingNanos) - median(newNanos)) / 1_000_000.0).isLessThan(50.0);
    }

    @Test
    void eventPropertiesContainOnlyCatalogKeys() throws Exception {
        String email = newEmail();
        signIn(email, "203.0.118.2");
        UUID business = jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ?", UUID.class,
                userIdByEmail(email));
        List<Map<String, Object>> events = jdbc.queryForList(
                "SELECT event_type, properties::text AS properties FROM domain_events WHERE business_id = ?", business);
        assertThat(events).hasSize(2);
        for (Map<String, Object> event : events) {
            JsonNode properties = JSON.readTree((String) event.get("properties"));
            Set<String> keys = new java.util.HashSet<>();
            properties.fieldNames().forEachRemaining(keys::add);
            String type = (String) event.get("event_type");
            assertThat(keys).isEqualTo(type.equals("account.created") ? Set.of("method") : Set.of("method", "isNewUser"));
        }
    }

    @Test
    void rateLimitMetricHasOnlyTheReasonLabel() throws Exception {
        String email = newEmail();
        startOk(email, "203.0.118.3");
        assertRateLimited(start(email, "203.0.118.3"), "OTP_RESEND_TOO_EARLY");

        List<Meter> meters = metrics.registry().find(AuthMetrics.RATE_LIMITED).meters().stream().toList();
        assertThat(meters).isNotEmpty();
        for (Meter meter : meters) {
            assertThat(meter.getId().getTags().stream().map(tag -> tag.getKey()).collect(Collectors.toSet()))
                    .containsExactly("reason");
            assertThat(meter.getId().getTag("reason")).matches("^[a-z_]+$").doesNotContain("@");
        }
        List<Meter> requests = metrics.registry().find(AuthMetrics.CODE_REQUEST).meters().stream().toList();
        assertThat(requests).isNotEmpty();
        for (Meter meter : requests) {
            assertThat(meter.getId().getTags().stream().map(tag -> tag.getKey()).collect(Collectors.toSet()))
                    .containsExactlyInAnyOrder("purpose", "result");
            assertThat(meter.getId().getTag("result")).isIn("sent", "rejected", "send_failed");
        }
    }

    private String dumpRedis() {
        StringBuilder dump = new StringBuilder();
        for (String key : redis.keys("*")) {
            dump.append(key).append('=');
            DataType type = redis.type(key);
            if (type == DataType.STRING) {
                dump.append(redis.opsForValue().get(key));
            } else if (type == DataType.HASH) {
                dump.append(redis.opsForHash().entries(key));
            } else if (type == DataType.ZSET) {
                Set<ZSetOperations.TypedTuple<String>> tuples = redis.opsForZSet().rangeWithScores(key, 0, -1);
                if (tuples != null) {
                    tuples.forEach(tuple -> dump.append(tuple.getValue()).append(':').append(tuple.getScore()).append(','));
                }
            } else {
                dump.append(type);
            }
            dump.append('\n');
        }
        return dump.toString();
    }

    private static JsonNode withoutChallengeId(JsonNode body) {
        com.fasterxml.jackson.databind.node.ObjectNode copy = body.deepCopy();
        copy.remove("challengeId");
        return copy;
    }

    private static double median(List<Long> values) {
        List<Long> sorted = new ArrayList<>(values);
        Collections.sort(sorted);
        return (sorted.get(sorted.size() / 2 - 1) + sorted.get(sorted.size() / 2)) / 2.0;
    }
}
