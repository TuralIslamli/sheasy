package app.sheasy.devices;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** SQL for {@code devices} (data-models §11). The FCM token is only ever a bind parameter. */
@Repository
class DeviceRepository {

    private final JdbcTemplate jdbc;

    DeviceRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Serializes registrations of one user, so the limit below holds under parallel requests. */
    void lockUser(UUID userId) {
        jdbc.queryForList("SELECT 1 FROM users WHERE id = ? FOR NO KEY UPDATE", userId);
    }

    /**
     * Rule 2 in one statement: the conflict target is the unique index {@code md5(fcm_token)} (D-51). A token of another
     * user is moved to {@code userId}; {@code id} and {@code created_at} stay.
     */
    DeviceView upsert(UUID userId, NewDevice device, Instant now) {
        return jdbc.queryForObject("INSERT INTO devices (id, user_id, fcm_token, platform, app_version, last_seen_at, created_at) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (md5(fcm_token)) DO UPDATE SET user_id = EXCLUDED.user_id, "
                + "platform = EXCLUDED.platform, app_version = EXCLUDED.app_version, last_seen_at = EXCLUDED.last_seen_at "
                + "RETURNING id, platform, created_at, last_seen_at",
                (rs, row) -> new DeviceView(rs.getObject("id", UUID.class), rs.getString("platform"),
                        rs.getObject("created_at", OffsetDateTime.class).toInstant(),
                        rs.getObject("last_seen_at", OffsetDateTime.class).toInstant()),
                UUID.randomUUID(), userId, device.fcmToken(), device.platform(), device.appVersion(), Timestamp.from(now),
                Timestamp.from(now));
    }

    /** Rule 3: keeps {@code keep} (just registered) and the 9 most recently seen others. */
    void trimToLimit(UUID userId, UUID keep) {
        jdbc.update("DELETE FROM devices WHERE id IN (SELECT id FROM devices WHERE user_id = ? AND id <> ? "
                + "ORDER BY last_seen_at DESC, id OFFSET 9)", userId, keep);
    }

    void delete(UUID userId, UUID deviceId) {
        jdbc.update("DELETE FROM devices WHERE id = ? AND user_id = ?", deviceId, userId);
    }
}
