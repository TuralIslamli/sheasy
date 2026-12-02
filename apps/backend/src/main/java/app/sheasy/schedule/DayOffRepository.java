package app.sheasy.schedule;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

/** SQL for {@code days_off} (data-models §6.3). Every statement is scoped by {@code businessId}. */
@Repository
class DayOffRepository {

    private static final String SELECT = "SELECT id, start_date, end_date, label, created_at, updated_at FROM days_off ";

    private static final RowMapper<DayOffView> VIEW = (rs, row) -> new DayOffView(rs.getObject("id", UUID.class),
            rs.getObject("start_date", LocalDate.class), rs.getObject("end_date", LocalDate.class), rs.getString("label"),
            rs.getObject("created_at", OffsetDateTime.class).toInstant(), rs.getObject("updated_at", OffsetDateTime.class).toInstant());

    private final JdbcTemplate jdbc;

    DayOffRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Ranges with {@code endDate ≥ today}, sorted by {@code startDate}. */
    List<DayOffView> listCurrent(UUID businessId, LocalDate today) {
        return jdbc.query(SELECT + "WHERE business_id = ? AND end_date >= ? ORDER BY start_date", VIEW, businessId, today);
    }

    Optional<DayOffView> find(UUID businessId, UUID id) {
        return jdbc.query(SELECT + "WHERE business_id = ? AND id = ?", VIEW, businessId, id).stream().findFirst();
    }

    boolean covers(UUID businessId, LocalDate date) {
        return Boolean.TRUE.equals(jdbc.queryForObject("SELECT EXISTS (SELECT 1 FROM days_off WHERE business_id = ? "
                + "AND start_date <= ? AND end_date >= ?)", Boolean.class, businessId, date, date));
    }

    /** The first range that shares a date with {@code [start, end]}, except {@code exceptId} (may be {@code null}). */
    Optional<UUID> overlapping(UUID businessId, LocalDate start, LocalDate end, UUID exceptId) {
        return jdbc.queryForList("SELECT id FROM days_off WHERE business_id = ? AND start_date <= ? AND end_date >= ? "
                + "AND id IS DISTINCT FROM ?::uuid ORDER BY start_date LIMIT 1", UUID.class, businessId, end, start, exceptId)
                .stream().findFirst();
    }

    int countCurrent(UUID businessId, LocalDate today) {
        return jdbc.queryForObject("SELECT count(*) FROM days_off WHERE business_id = ? AND end_date >= ?", Integer.class,
                businessId, today);
    }

    void insert(UUID businessId, UUID id, LocalDate start, LocalDate end, String label, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date, label, created_at, updated_at) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?)", id, businessId, start, end, label, timestamp, timestamp);
    }

    void update(UUID businessId, UUID id, LocalDate start, LocalDate end, String label, Instant now) {
        jdbc.update("UPDATE days_off SET start_date = ?, end_date = ?, label = ?, updated_at = ? WHERE id = ? AND business_id = ?",
                start, end, label, Timestamp.from(now), id, businessId);
    }

    void delete(UUID businessId, UUID id) {
        jdbc.update("DELETE FROM days_off WHERE id = ? AND business_id = ?", id, businessId);
    }

    /** The per-business lock (data-models §3), released at the end of the surrounding transaction. */
    void lockBusiness(UUID businessId) {
        jdbc.queryForList("SELECT id FROM businesses WHERE id = ? FOR UPDATE", UUID.class, businessId);
    }
}
