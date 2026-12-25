package app.sheasy.appointments;

import app.sheasy.clients.AppointmentView;
import java.math.BigDecimal;
import java.sql.PreparedStatement;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.function.Consumer;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

/**
 * SQL for {@code appointments} (data-models §9). Every statement is scoped by {@code businessId} and parameterized; the
 * only concatenated parts are fixed SQL fragments and a list of {@code ?} placeholders.
 */
@Repository
class AppointmentRepository {

    /** BOOK-04 S1: an online booking the master has not seen; needs the alias {@code a}. */
    private static final String UNSEEN = "a.source = 'online' AND a.seen_at IS NULL";

    private static final String SELECT = "SELECT a.id, a.client_id, c.name AS client_name, c.phone_number AS client_phone, "
            + "a.service_id, a.service_name, a.duration_minutes, a.price_amount, a.starts_at, a.ends_at, a.status, a.source, "
            + "a.booked_name, a.notes, a.created_at, a.updated_at, "
            + UNSEEN + " AS unseen FROM appointments a "
            + "LEFT JOIN clients c ON c.id = a.client_id AND c.business_id = a.business_id ";

    private static final RowMapper<AppointmentView> VIEW = (rs, row) -> new AppointmentView(rs.getObject("id", UUID.class),
            rs.getObject("client_id", UUID.class), rs.getString("client_name"), rs.getString("client_phone"),
            rs.getObject("service_id", UUID.class), rs.getString("service_name"), rs.getInt("duration_minutes"),
            rs.getBigDecimal("price_amount"), rs.getObject("starts_at", OffsetDateTime.class).toInstant(),
            rs.getObject("ends_at", OffsetDateTime.class).toInstant(), rs.getString("status"), rs.getString("source"),
            rs.getString("booked_name"), rs.getString("notes"), rs.getObject("created_at", OffsetDateTime.class).toInstant(),
            rs.getObject("updated_at", OffsetDateTime.class).toInstant(), rs.getBoolean("unseen"));

    private final JdbcTemplate jdbc;

    AppointmentRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** The per-business lock (data-models §3): every write and its overlap check run after it. */
    void lockBusiness(UUID businessId) {
        jdbc.queryForList("SELECT id FROM businesses WHERE id = ? FOR UPDATE", UUID.class, businessId);
    }

    boolean clientExists(UUID businessId, UUID clientId) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM clients WHERE business_id = ? AND id = ?)", Boolean.class, businessId, clientId));
    }

    Optional<AppointmentView> find(UUID businessId, UUID id) {
        return jdbc.query(SELECT + "WHERE a.business_id = ? AND a.id = ?", VIEW, businessId, id).stream().findFirst();
    }

    /**
     * Appointments with {@code startsAt} in {@code [from, to)}, sorted by {@code startsAt}, at most {@code limit} rows;
     * {@code statuses} are valid enum names; {@code unseenOnly} keeps unseen online bookings (BOOK-04).
     */
    List<AppointmentView> list(UUID businessId, Instant from, Instant to, Collection<AppointmentStatus> statuses, boolean unseenOnly,
                               int limit) {
        List<Object> args = new ArrayList<>(List.of(businessId, Timestamp.from(from), Timestamp.from(to)));
        StringBuilder sql = new StringBuilder(SELECT).append("WHERE a.business_id = ? AND a.starts_at >= ? AND a.starts_at < ?");
        if (!statuses.isEmpty()) {
            sql.append(" AND a.status IN (").append(String.join(",", statuses.stream().map(s -> "?").toList())).append(")");
            statuses.forEach(status -> args.add(status.name()));
        }
        if (unseenOnly) {
            sql.append(" AND ").append(UNSEEN);
        }
        args.add(limit);
        return jdbc.query(sql.append(" ORDER BY a.starts_at, a.id LIMIT ?").toString(), VIEW, args.toArray());
    }

    /**
     * Streams scheduled appointments with {@code startsAt} in {@code [from, to)}, sorted by {@code startsAt}, one row at a
     * time (PROFILE-05, Leyla F-1): only the needed columns, and the driver fetches 500 rows per round trip, so memory does
     * not grow with the number of appointments. Must run inside a transaction (the PostgreSQL cursor needs autocommit off).
     */
    void forEachScheduled(UUID businessId, Instant from, Instant to, Consumer<ScheduledAppointment> action) {
        jdbc.query(connection -> {
            PreparedStatement statement = connection.prepareStatement("SELECT a.id, a.client_id, c.name, c.phone_number, "
                    + "a.service_name, a.source, a.starts_at, a.ends_at FROM appointments a "
                    + "LEFT JOIN clients c ON c.id = a.client_id AND c.business_id = a.business_id "
                    + "WHERE a.business_id = ? AND a.status = 'scheduled' AND a.starts_at >= ? AND a.starts_at < ? "
                    + "ORDER BY a.starts_at, a.id");
            statement.setObject(1, businessId);
            statement.setTimestamp(2, Timestamp.from(from));
            statement.setTimestamp(3, Timestamp.from(to));
            statement.setFetchSize(500);
            return statement;
        }, (RowCallbackHandler) rs -> action.accept(new ScheduledAppointment(rs.getObject("id", UUID.class),
                rs.getObject("client_id", UUID.class), rs.getString("name"), rs.getString("phone_number"),
                rs.getString("service_name"), rs.getString("source"), rs.getObject("starts_at", OffsetDateTime.class).toInstant(),
                rs.getObject("ends_at", OffsetDateTime.class).toInstant())));
    }

    /** Scheduled appointments with {@code startsAt > now}, counted up to {@code cap} (TECH-44). */
    int countFuture(UUID businessId, Instant now, int cap) {
        return jdbc.queryForObject("SELECT count(*) FROM (SELECT 1 FROM appointments WHERE business_id = ? "
                + "AND status = 'scheduled' AND starts_at > ? LIMIT ?) f", Integer.class, businessId, Timestamp.from(now), cap);
    }

    /** Non-cancelled appointments that overlap {@code [startsAt, endsAt)}, except {@code exceptId} (may be {@code null}). */
    List<Conflict> conflicts(UUID businessId, Instant startsAt, Instant endsAt, UUID exceptId) {
        return jdbc.query("SELECT id, starts_at, ends_at FROM appointments WHERE business_id = ? AND status <> 'cancelled' "
                        + "AND starts_at < ? AND ? < ends_at AND id IS DISTINCT FROM ?::uuid ORDER BY starts_at, id",
                (rs, row) -> new Conflict(rs.getObject("id", UUID.class), rs.getObject("starts_at", OffsetDateTime.class).toInstant(),
                        rs.getObject("ends_at", OffsetDateTime.class).toInstant()),
                businessId, Timestamp.from(endsAt), Timestamp.from(startsAt), exceptId);
    }

    /** @param source {@code manual} or {@code online}; {@code bookedName} only for an online booking (BOOKING-02 rule 12) */
    void insert(UUID businessId, UUID id, UUID clientId, UUID serviceId, String serviceName, int durationMinutes,
                BigDecimal price, Instant startsAt, Instant endsAt, String notes, String source, String bookedName, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, "
                        + "price_amount, starts_at, ends_at, status, source, booked_name, notes, created_at, updated_at) "
                        + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'scheduled', ?, ?, ?, ?, ?)", id, businessId, clientId, serviceId,
                serviceName, durationMinutes, price, Timestamp.from(startsAt), Timestamp.from(endsAt), source, bookedName, notes,
                timestamp, timestamp);
    }

    String clientName(UUID businessId, UUID clientId) {
        return jdbc.queryForObject("SELECT name FROM clients WHERE business_id = ? AND id = ?", String.class, businessId, clientId);
    }

    /** Writes the edited values of a scheduled appointment; {@code source} and {@code status} never change here. */
    void update(UUID businessId, UUID id, UUID clientId, UUID serviceId, String serviceName, int durationMinutes,
                BigDecimal price, Instant startsAt, Instant endsAt, String notes, Instant now) {
        jdbc.update("UPDATE appointments SET client_id = ?, service_id = ?, service_name = ?, duration_minutes = ?, "
                        + "price_amount = ?, starts_at = ?, ends_at = ?, notes = ?, updated_at = ? WHERE id = ? AND business_id = ?",
                clientId, serviceId, serviceName, durationMinutes, price, Timestamp.from(startsAt), Timestamp.from(endsAt), notes,
                Timestamp.from(now), id, businessId);
    }

    void setStatus(UUID businessId, UUID id, AppointmentStatus status, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("UPDATE appointments SET status = ?, status_changed_at = ?, "
                        + "cancelled_at = CASE WHEN ?::boolean THEN ?::timestamptz ELSE cancelled_at END, updated_at = ? WHERE id = ? AND business_id = ?",
                status.name(), timestamp, status == AppointmentStatus.cancelled, timestamp, timestamp, id, businessId);
    }

    /**
     * BOOK-04 S2: one atomic statement, scoped by business; a repeat keeps the first time, {@code updated_at} stays.
     *
     * @return {@code false} when nothing changed (already seen, manual, another business's or unknown)
     */
    boolean markSeen(UUID businessId, UUID id, Instant now) {
        return jdbc.update("UPDATE appointments a SET seen_at = ? WHERE a.id = ? AND a.business_id = ? AND " + UNSEEN,
                Timestamp.from(now), id, businessId) == 1;
    }

    /** One overlapping appointment of {@code details.conflicts}. */
    record Conflict(UUID id, Instant startsAt, Instant endsAt) {
    }
}
