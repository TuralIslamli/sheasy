package app.sheasy.booking;

import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.SafeThrowable;
import app.sheasy.common.ratelimit.RateLimiter;
import app.sheasy.profile.SlugService;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import java.time.Clock;
import java.time.Duration;
import java.util.Arrays;
import java.util.Locale;
import java.util.Optional;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import tools.jackson.databind.ObjectMapper;

/**
 * {@code POST /v1/public/masters/{slug}/bookings} (BOOKING-02 flow): idempotency → L4 → honeypot → Turnstile → the
 * locked transaction ({@link OnlineBookingWriter}) → after commit the {@link BookingCreated} event and the stored
 * {@code 201}. Logs carry only the limit id, the master id and the trace id (MDC), never name, phone, device id, key or
 * token.
 */
@Service
public class PublicBookingService {

    static final String LIMIT_METRIC = "booking.limit";
    static final String HONEYPOT_METRIC = "booking.honeypot";
    private static final Logger log = LoggerFactory.getLogger(PublicBookingService.class);

    private final BookingIdempotency idempotency;
    private final RateLimiter rateLimiter;
    private final BookingLimits limits;
    private final TurnstileVerifier captcha;
    private final SlugService slugs;
    private final OnlineBookingWriter writer;
    private final PiiHasher hasher;
    private final ApplicationEventPublisher events;
    private final StringRedisTemplate redis;
    private final ObjectMapper mapper;
    private final Clock clock;
    private final MeterRegistry registry;

    PublicBookingService(BookingIdempotency idempotency, RateLimiter rateLimiter, BookingLimits limits, TurnstileVerifier captcha,
                         SlugService slugs, OnlineBookingWriter writer, PiiHasher hasher, ApplicationEventPublisher events,
                         StringRedisTemplate redis, ObjectMapper mapper, Clock clock, ObjectProvider<MeterRegistry> registry) {
        this.idempotency = idempotency;
        this.rateLimiter = rateLimiter;
        this.limits = limits;
        this.captcha = captcha;
        this.slugs = slugs;
        this.writer = writer;
        this.hasher = hasher;
        this.events = events;
        this.redis = redis;
        this.mapper = mapper;
        this.clock = clock;
        // Without an actuator metrics registry the counters are still kept in memory (as AuthMetrics).
        this.registry = registry.getIfAvailable(SimpleMeterRegistry::new);
    }

    /**
     * @param limitIp   client IP as the limit key ({@code RequestContext.limitIp}, IPv6 /64)
     * @param deviceId  canonical lower-case UUID of {@code X-Device-Id}
     */
    public PublicBookingConfirmation book(String slug, UUID idempotencyKey, String deviceId, String limitIp, NewBooking booking) {
        // Rule 6: the body hash without captchaToken (and website, which never reaches a stored 201).
        String requestHash = hasher.hash(mapper.writeValueAsString(Arrays.asList(slug.toLowerCase(Locale.ROOT),
                String.valueOf(booking.serviceId()), booking.startsAt().toString(), booking.clientName(), booking.clientPhone(),
                booking.locale().name())));
        Optional<PublicBookingConfirmation> replay = idempotency.claim(idempotencyKey, requestHash);
        if (replay.isPresent()) {
            return replay.get();
        }
        UUID businessId = null;
        PublicBookingConfirmation confirmation;
        try {
            String ipHash = hasher.hash(limitIp);
            // L4 counts every attempt; one refused by the hourly window does not spend the daily one (TECH-137).
            boolean allowed = rateLimiter.hit("rl:public:post:" + ipHash + ":h", limits.l4IpHourly, Duration.ofHours(1)).allowed()
                    && rateLimiter.hit("rl:public:post:" + ipHash + ":d", limits.l4IpDaily, Duration.ofHours(24)).allowed();
            if (!allowed) {
                throw new BookingLimitReached("L4");
            }
            if (booking.website() != null && !booking.website().isEmpty()) {
                Counter.builder(HONEYPOT_METRIC).register(registry).increment();
                throw new ApiException(HttpStatus.UNPROCESSABLE_CONTENT, ErrorCode.BOOKING_REJECTED, "Booking rejected");
            }
            captcha.verify(booking.captchaToken());
            businessId = slugs.resolve(slug);
            confirmation = writer.create(businessId, booking, hasher.hash(booking.clientPhone()), ipHash, hasher.hash(deviceId),
                    clock.instant());
        } catch (RuntimeException e) {
            // Leyla F-8: a Redis failure here must not replace the original 4xx with a 500.
            try {
                idempotency.release(idempotencyKey);
            } catch (RuntimeException redisError) {
                log.warn("booking_idempotency_release_error {}", SafeThrowable.describe(redisError));
            }
            if (e instanceof BookingLimitReached reached) {
                try {
                    limitReached(reached.limit(), businessId);
                } catch (RuntimeException redisError) {
                    log.warn("booking_limit_alert_error {}", SafeThrowable.describe(redisError));
                }
            }
            throw e;
        }
        try {
            events.publishEvent(new BookingCreated(businessId, confirmation.bookingId()));
        } catch (RuntimeException e) {
            // The booking is committed: a failing listener (push) never changes the 201 (BOOKING-02 security AC).
            log.error("booking_created_listener_error {}", SafeThrowable.describe(e));
        }
        try {
            idempotency.complete(idempotencyKey, requestHash, confirmation);
        } catch (RuntimeException e) {
            // Leyla F-1: the booking is committed, so the client gets its 201; a retry with this key then gives 409.
            log.warn("booking_idempotency_store_error {}", SafeThrowable.describe(e));
        }
        return confirmation;
    }

    private void limitReached(String limit, UUID businessId) {
        Counter.builder(LIMIT_METRIC).tag("limit", limit).register(registry).increment();
        log.info("booking_limit limit={} masterId={}", limit, businessId);
        // Rule 10 L5: one WARN per master per 24 h for the team alert.
        if ("L5".equals(limit) && Boolean.TRUE.equals(redis.opsForValue()
                .setIfAbsent("booking:l5:alert:" + businessId, "1", Duration.ofHours(24)))) {
            log.warn("booking_master_daily_limit masterId={}", businessId);
        }
    }

    MeterRegistry registry() {
        return registry;
    }
}
