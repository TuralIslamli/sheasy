package app.sheasy.schedule;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** SQL for {@code special_days} and {@code special_day_breaks} (data-models §6.4–6.5). Every method is scoped by {@code businessId}. */
@Repository
class SpecialDayRepository {

    private final JdbcTemplate jdbc;

    SpecialDayRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Special days of {@code [from, to]} sorted by date, breaks by start. One statement, so days and breaks come from one snapshot. */
    List<SpecialDayView> list(UUID businessId, LocalDate from, LocalDate to) {
        List<SpecialDayView> days = new ArrayList<>();
        jdbc.query("SELECT d.local_date, d.start_time, d.end_time, d.created_at, d.updated_at, b.start_time AS break_start, "
                + "b.end_time AS break_end FROM special_days d LEFT JOIN special_day_breaks b "
                + "ON b.business_id = d.business_id AND b.local_date = d.local_date "
                + "WHERE d.business_id = ? AND d.local_date BETWEEN ? AND ? ORDER BY d.local_date, b.start_time", rs -> {
            LocalDate date = rs.getObject("local_date", LocalDate.class);
            if (days.isEmpty() || !days.getLast().date().equals(date)) {
                days.add(new SpecialDayView(date, new DaySchedule(date.getDayOfWeek().getValue(),
                        rs.getObject("start_time", LocalTime.class), rs.getObject("end_time", LocalTime.class), new ArrayList<>()),
                        rs.getObject("created_at", OffsetDateTime.class).toInstant(),
                        rs.getObject("updated_at", OffsetDateTime.class).toInstant()));
            }
            LocalTime breakStart = rs.getObject("break_start", LocalTime.class);
            if (breakStart != null) {
                days.getLast().hours().breaks().add(new TimeRange(breakStart, rs.getObject("break_end", LocalTime.class)));
            }
        }, businessId, from, to);
        return days;
    }

    /** Deletes the special day of {@code date} (breaks cascade) and inserts {@code hours}. */
    void replace(UUID businessId, LocalDate date, DaySchedule hours, Instant now) {
        delete(businessId, date, date);
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("INSERT INTO special_days (business_id, local_date, start_time, end_time, created_at, updated_at) "
                + "VALUES (?, ?, ?, ?, ?, ?)", businessId, date, hours.start(), hours.end(), timestamp, timestamp);
        for (TimeRange pause : hours.breaks()) {
            jdbc.update("INSERT INTO special_day_breaks (id, business_id, local_date, start_time, end_time, created_at) "
                    + "VALUES (?, ?, ?, ?, ?, ?)", UUID.randomUUID(), businessId, date, pause.start(), pause.end(), timestamp);
        }
    }

    /** @return the number of deleted special days of {@code [from, to]} */
    int delete(UUID businessId, LocalDate from, LocalDate to) {
        return jdbc.update("DELETE FROM special_days WHERE business_id = ? AND local_date BETWEEN ? AND ?", businessId, from, to);
    }
}
