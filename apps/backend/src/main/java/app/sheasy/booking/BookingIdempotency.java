package app.sheasy.booking;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * {@code idem:booking:{key}} (BOOKING-02 rule 6, data-models §14). The first request claims the key with a pending value
 * {@code {requestHash}}; after its {@code 201} the value becomes {@code {requestHash, status, responseBody}} for 24 h.
 * Any other outcome deletes the claim: only {@code 201} is stored. Values hold PII and are never logged.
 */
@Component
class BookingIdempotency {

    static final Duration TTL = Duration.ofHours(24);
    static final Duration PENDING_TTL = Duration.ofSeconds(30);
    static final Duration WAIT = Duration.ofSeconds(5);
    private static final Duration POLL = Duration.ofMillis(100);

    private final StringRedisTemplate redis;
    private final ObjectMapper mapper;

    BookingIdempotency(StringRedisTemplate redis, ObjectMapper mapper) {
        this.redis = redis;
        this.mapper = mapper;
    }

    /**
     * @return the stored {@code 201} body (replay), or empty when this request now owns the key and must run
     * @throws ApiException {@code 409 IDEMPOTENCY_CONFLICT}: another body, or the first request is not done within 5 s
     */
    Optional<PublicBookingConfirmation> claim(UUID key, String requestHash) {
        String pending = mapper.writeValueAsString(Map.of("requestHash", requestHash));
        long deadline = System.nanoTime() + WAIT.toNanos();
        while (true) {
            if (Boolean.TRUE.equals(redis.opsForValue().setIfAbsent(redisKey(key), pending, PENDING_TTL))) {
                return Optional.empty();
            }
            String value = redis.opsForValue().get(redisKey(key));
            if (value != null) {
                JsonNode stored = mapper.readTree(value);
                if (!requestHash.equals(stored.path("requestHash").asString())) {
                    throw conflict();
                }
                if (stored.has("responseBody")) {
                    return Optional.of(mapper.treeToValue(stored.get("responseBody"), PublicBookingConfirmation.class));
                }
            }
            if (System.nanoTime() > deadline) {
                throw conflict();
            }
            sleep();
        }
    }

    void complete(UUID key, String requestHash, PublicBookingConfirmation body) {
        Map<String, Object> value = new LinkedHashMap<>();
        value.put("requestHash", requestHash);
        value.put("status", 201);
        value.put("responseBody", body);
        redis.opsForValue().set(redisKey(key), mapper.writeValueAsString(value), TTL);
    }

    // shortcut: plain DEL; a claim that outlived PENDING_TTL could delete a newer claim, the slot lock still prevents a double booking.
    void release(UUID key) {
        redis.delete(redisKey(key));
    }

    private static String redisKey(UUID key) {
        return "idem:booking:" + key;
    }

    private static ApiException conflict() {
        return new ApiException(HttpStatus.CONFLICT, ErrorCode.IDEMPOTENCY_CONFLICT, "Idempotency-Key was used with another request");
    }

    private static void sleep() {
        try {
            Thread.sleep(POLL.toMillis());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw conflict();
        }
    }
}
