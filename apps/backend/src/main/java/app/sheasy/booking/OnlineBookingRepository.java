package app.sheasy.booking;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** SQL for {@code online_bookings} (data-models §10): hashes only, never a raw phone, IP or device id. */
@Repository
class OnlineBookingRepository {

    private final JdbcTemplate jdbc;

    OnlineBookingRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Current values of the DB limits (release-1 §6.13); windows end at the application clock {@code now}. */
    Counts counts(UUID businessId, String phoneHash, String deviceHash, String ipHash, Instant now) {
        Timestamp dayAgo = Timestamp.from(now.minus(Duration.ofHours(24)));
        return jdbc.queryForObject("SELECT "
                        + "(SELECT count(*) FROM online_bookings o JOIN appointments a ON a.id = o.appointment_id "
                        + " WHERE o.business_id = ? AND o.client_phone_hash = ? AND a.status = 'scheduled' AND a.starts_at > ?) AS l1, "
                        + "(SELECT count(*) FROM online_bookings WHERE client_phone_hash = ? AND created_at > ?) AS l2, "
                        + "(SELECT count(*) FROM online_bookings WHERE device_hash = ? AND created_at > ?) AS l3, "
                        + "(SELECT count(*) FROM online_bookings WHERE business_id = ? AND created_at > ?) AS l5, "
                        + "(SELECT count(*) FROM online_bookings WHERE business_id = ? AND ip_hash = ? AND created_at > ?) AS l7",
                (rs, row) -> new Counts(rs.getLong("l1"), rs.getLong("l2"), rs.getLong("l3"), rs.getLong("l5"), rs.getLong("l7")),
                businessId, phoneHash, Timestamp.from(now), phoneHash, dayAgo, deviceHash, dayAgo, businessId, dayAgo,
                businessId, ipHash, dayAgo);
    }

    void insert(UUID appointmentId, UUID businessId, String phoneHash, String ipHash, String deviceHash, String locale,
                String privacyPolicyVersion, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("INSERT INTO online_bookings (appointment_id, business_id, client_phone_hash, ip_hash, device_hash, locale, "
                        + "consent_accepted_at, privacy_policy_version, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                appointmentId, businessId, phoneHash, ipHash, deviceHash, locale, timestamp, privacyPolicyVersion, timestamp);
    }

    record Counts(long l1, long l2, long l3, long l5, long l7) {
    }
}
