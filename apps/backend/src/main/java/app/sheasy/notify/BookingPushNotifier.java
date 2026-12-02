package app.sheasy.notify;

import app.sheasy.booking.BookingCreated;
import app.sheasy.common.logging.SafeThrowable;
import app.sheasy.devices.DeviceService;
import app.sheasy.devices.PushTarget;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.DisposableBean;
import org.springframework.context.event.EventListener;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;
import org.springframework.stereotype.Component;

/**
 * NOTIFY-02: push to the master's devices about a new online booking. {@link BookingCreated} is published after the
 * commit, so the listener only hands the work to its own small scheduler and returns: the booking response never waits.
 * Retries (2 / 10 / 60 s) are scheduled tasks, not sleeps, so no thread is held between attempts. Logs carry the
 * appointment id, the device id and a result code only.
 */
@Component
class BookingPushNotifier implements DisposableBean {

    static final List<Duration> RETRY_DELAYS = List.of(Duration.ofSeconds(2), Duration.ofSeconds(10), Duration.ofSeconds(60));
    static final Duration DEDUPE_TTL = Duration.ofHours(24);
    static final Duration MESSAGE_TTL = Duration.ofDays(1);
    private static final Logger log = LoggerFactory.getLogger(BookingPushNotifier.class);

    private final JdbcTemplate jdbc;
    private final DeviceService devices;
    private final PushSender sender;
    private final StringRedisTemplate redis;
    private final Clock clock;
    private final ZoneId zone;
    // shortcut: in memory, so a restart drops pushes still waiting for a retry (≤ 72 s); a durable queue if that matters.
    private final ThreadPoolTaskScheduler scheduler = new ThreadPoolTaskScheduler();
    private List<Duration> retryDelays = RETRY_DELAYS; // not final: tests shorten it

    BookingPushNotifier(JdbcTemplate jdbc, DeviceService devices, PushSender sender, StringRedisTemplate redis, Clock clock,
                        ZoneId businessZone) {
        this.jdbc = jdbc;
        this.devices = devices;
        this.sender = sender;
        this.redis = redis;
        this.clock = clock;
        this.zone = businessZone;
        // Not a bean: a TaskScheduler bean would replace Boot's applicationTaskExecutor.
        scheduler.setPoolSize(2);
        scheduler.setThreadNamePrefix("push-");
        scheduler.initialize();
    }

    @Override
    public void destroy() {
        scheduler.shutdown();
    }

    @EventListener
    void on(BookingCreated event) {
        scheduler.execute(() -> notify(event));
    }

    private void notify(BookingCreated event) {
        UUID appointmentId = event.appointmentId();
        try {
            List<Booking> found = jdbc.query("SELECT a.starts_at, a.service_name, COALESCE(a.booked_name, c.name) AS client_name "
                            + "FROM appointments a JOIN clients c ON c.business_id = a.business_id AND c.id = a.client_id "
                            + "WHERE a.id = ? AND a.business_id = ?",
                    (rs, row) -> new Booking(rs.getTimestamp("starts_at").toInstant(), rs.getString("service_name"),
                            rs.getString("client_name")), appointmentId, event.businessId());
            if (found.isEmpty()) {
                return; // deleted meanwhile: nothing to say
            }
            Booking booking = found.get(0);
            ZonedDateTime startsAt = booking.startsAt().atZone(zone);
            LocalDate today = LocalDate.now(clock.withZone(zone));
            Instant expiresAt = clock.instant().plus(MESSAGE_TTL);
            for (PushTarget target : devices.pushTargets(event.businessId())) {
                if (claim(appointmentId, target.id())) {
                    attempt(new PushMessage(target.fcmToken(), PushTexts.title(target.locale()),
                            PushTexts.body(target.locale(), booking.clientName(), booking.serviceName(), startsAt, today),
                            appointmentId, expiresAt), target.id(), 0);
                }
            }
        } catch (RuntimeException e) {
            log.error("push_error appointmentId={} {}", appointmentId, SafeThrowable.describe(e));
        }
    }

    /**
     * Rule 9. Claimed before sending ({@code SET NX}), so two deliveries of one event racing each other send once. Redis
     * down → send anyway: a master missing a new booking is worse than a rare duplicate push.
     */
    private boolean claim(UUID appointmentId, UUID deviceId) {
        try {
            return !Boolean.FALSE.equals(redis.opsForValue().setIfAbsent(
                    "push:booking:" + appointmentId + ":" + deviceId, "1", DEDUPE_TTL));
        } catch (RuntimeException e) {
            log.warn("push_dedupe_unavailable appointmentId={} device={}", appointmentId, deviceId);
            return true;
        }
    }

    private void attempt(PushMessage message, UUID deviceId, int retry) {
        try {
            // D-82: every attempt, retries included, only while the appointment is still scheduled.
            if (!jdbc.queryForList("SELECT 1 FROM appointments WHERE id = ? AND status = 'scheduled'", message.appointmentId()).isEmpty()) {
                send(message, deviceId, retry);
            } else {
                log.info("push_skipped_cancelled appointmentId={} device={}", message.appointmentId(), deviceId);
            }
        } catch (RuntimeException e) {
            log.error("push_error appointmentId={} device={} {}", message.appointmentId(), deviceId, SafeThrowable.describe(e));
        }
    }

    private void send(PushMessage message, UUID deviceId, int retry) {
        PushSender.Result result = sender.send(message);
        switch (result.outcome()) {
            case SENT -> log.info("push_sent appointmentId={} device={}", message.appointmentId(), deviceId);
            case INVALID_TOKEN -> {
                devices.deleteInvalid(deviceId);
                log.info("push_device_removed appointmentId={} device={} code={}", message.appointmentId(), deviceId, result.code());
            }
            case RETRY -> {
                if (retry < retryDelays.size()) {
                    scheduler.schedule(() -> attempt(message, deviceId, retry + 1), Instant.now().plus(retryDelays.get(retry)));
                } else {
                    failed(message, deviceId, result.code());
                }
            }
            case FAILED -> failed(message, deviceId, result.code());
        }
    }

    private static void failed(PushMessage message, UUID deviceId, String code) {
        log.warn("push_failed appointmentId={} device={} code={}", message.appointmentId(), deviceId, code);
    }

    private record Booking(Instant startsAt, String serviceName, String clientName) {

        @Override
        public String toString() {
            return "Booking[***]";
        }
    }
}
