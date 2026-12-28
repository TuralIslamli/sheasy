package app.sheasy.devices;

import app.sheasy.auth.AppLocale;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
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
    Upserted upsert(UUID userId, NewDevice device, Instant now) {
        // «prev» is read from the statement snapshot: who owned the token before (F-2); no row means a new token. Metrics only, so no lock.
        return jdbc.queryForObject("WITH prev AS (SELECT user_id FROM devices WHERE md5(fcm_token) = md5(?)) "
                + "INSERT INTO devices (id, user_id, fcm_token, platform, app_version, last_seen_at, created_at) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (md5(fcm_token)) DO UPDATE SET user_id = EXCLUDED.user_id, "
                + "platform = EXCLUDED.platform, app_version = EXCLUDED.app_version, last_seen_at = EXCLUDED.last_seen_at "
                + "RETURNING id, platform, created_at, last_seen_at, (SELECT user_id FROM prev) AS previous_user_id",
                (rs, row) -> new Upserted(new DeviceView(rs.getObject("id", UUID.class), rs.getString("platform"),
                        rs.getObject("created_at", OffsetDateTime.class).toInstant(),
                        rs.getObject("last_seen_at", OffsetDateTime.class).toInstant()),
                        rs.getObject("previous_user_id", UUID.class)),
                device.fcmToken(), UUID.randomUUID(), userId, device.fcmToken(), device.platform(), device.appVersion(), Timestamp.from(now),
                Timestamp.from(now));
    }

    /** Rule 3: keeps {@code keep} (just registered) and the 9 most recently seen others. */
    void trimToLimit(UUID userId, UUID keep) {
        jdbc.update("DELETE FROM devices WHERE id IN (SELECT id FROM devices WHERE user_id = ? AND id <> ? "
                + "ORDER BY last_seen_at DESC, id OFFSET 9)", userId, keep);
    }

    int deleteAll(UUID userId) {
        return jdbc.update("DELETE FROM devices WHERE user_id = ?", userId);
    }

    int deleteAllExcept(UUID userId, UUID keepDeviceId) {
        return jdbc.update("DELETE FROM devices WHERE user_id = ? AND id <> ?", userId, keepDeviceId);
    }

    /** @param previousUserId owner before the call, {@code null} for a new token */
    record Upserted(DeviceView view, UUID previousUserId) {
    }

    /** NOTIFY-02 rule 2 (D-59): devices of every owner of the business, seen at {@code seenSince} or later (TECH-148). */
    List<PushTarget> pushTargets(UUID businessId, Instant seenSince) {
        return jdbc.query("SELECT d.id, d.fcm_token, u.locale FROM devices d "
                        + "JOIN business_members m ON m.user_id = d.user_id AND m.role = 'owner' JOIN users u ON u.id = d.user_id "
                        + "WHERE m.business_id = ? AND d.last_seen_at >= ?",
                (rs, row) -> new PushTarget(rs.getObject("id", UUID.class), rs.getString("fcm_token"),
                        AppLocale.valueOf(rs.getString("locale"))), businessId, Timestamp.from(seenSince));
    }

    /** TECH-148 rule 2: the complement of the filter in {@link #pushTargets}. */
    int deleteSeenBefore(Instant cutoff) {
        return jdbc.update("DELETE FROM devices WHERE last_seen_at < ?", Timestamp.from(cutoff));
    }

    void deleteById(UUID deviceId) {
        jdbc.update("DELETE FROM devices WHERE id = ?", deviceId);
    }

    void delete(UUID userId, UUID deviceId) {
        jdbc.update("DELETE FROM devices WHERE id = ? AND user_id = ?", deviceId, userId);
    }
}
