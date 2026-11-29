package app.sheasy.schedule;

import java.sql.Timestamp;
import java.time.LocalTime;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** SQL for {@code working_days} and {@code working_breaks} (data-models §6). Every method is scoped by {@code businessId}. */
@Repository
class WorkingHoursRepository {

    private static final String SELECT = "SELECT d.weekday, d.start_time, d.end_time, b.start_time AS break_start, "
            + "b.end_time AS break_end FROM working_days d LEFT JOIN working_breaks b "
            + "ON b.business_id = d.business_id AND b.weekday = d.weekday WHERE d.business_id = ? ";
    private static final String ORDER = "ORDER BY d.weekday, b.start_time";

    private final JdbcTemplate jdbc;

    WorkingHoursRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Working weekdays sorted by weekday. One statement, so days and breaks come from the same snapshot. */
    List<DaySchedule> findWeek(UUID businessId) {
        return group(jdbc.query(SELECT + ORDER, (rs, row) -> new Row(rs.getInt("weekday"),
                rs.getObject("start_time", LocalTime.class), rs.getObject("end_time", LocalTime.class),
                rs.getObject("break_start", LocalTime.class), rs.getObject("break_end", LocalTime.class)), businessId));
    }

    Optional<DaySchedule> findDay(UUID businessId, int weekday) {
        return group(jdbc.query(SELECT + "AND d.weekday = ? " + ORDER, (rs, row) -> new Row(rs.getInt("weekday"),
                rs.getObject("start_time", LocalTime.class), rs.getObject("end_time", LocalTime.class),
                rs.getObject("break_start", LocalTime.class), rs.getObject("break_end", LocalTime.class)),
                businessId, weekday)).stream().findFirst();
    }

    /** Takes the per-business lock (release-1 §6.9.1 rule 5); released at the end of the surrounding transaction. */
    void lockBusiness(UUID businessId) {
        jdbc.queryForList("SELECT id FROM businesses WHERE id = ? FOR UPDATE", businessId);
    }

    /** Deletes all days of the business (breaks cascade) and inserts {@code days}. */
    void replaceWeek(UUID businessId, List<DaySchedule> days, OffsetDateTime now) {
        jdbc.update("DELETE FROM working_days WHERE business_id = ?", businessId);
        Timestamp timestamp = Timestamp.from(now.toInstant());
        for (DaySchedule day : days) {
            jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time, created_at, updated_at) "
                    + "VALUES (?, ?, ?, ?, ?, ?)", businessId, day.weekday(), day.start(), day.end(), timestamp, timestamp);
            for (TimeRange pause : day.breaks()) {
                jdbc.update("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time, created_at) "
                        + "VALUES (?, ?, ?, ?, ?, ?)", UUID.randomUUID(), businessId, day.weekday(), pause.start(),
                        pause.end(), timestamp);
            }
        }
    }

    private static List<DaySchedule> group(List<Row> rows) {
        Map<Integer, Row> periods = new LinkedHashMap<>();
        Map<Integer, List<TimeRange>> breaks = new LinkedHashMap<>();
        for (Row row : rows) {
            periods.putIfAbsent(row.weekday(), row);
            List<TimeRange> dayBreaks = breaks.computeIfAbsent(row.weekday(), key -> new ArrayList<>());
            if (row.breakStart() != null) {
                dayBreaks.add(new TimeRange(row.breakStart(), row.breakEnd()));
            }
        }
        return periods.values().stream()
                .map(row -> new DaySchedule(row.weekday(), row.start(), row.end(), List.copyOf(breaks.get(row.weekday()))))
                .toList();
    }

    private record Row(int weekday, LocalTime start, LocalTime end, LocalTime breakStart, LocalTime breakEnd) {
    }
}
