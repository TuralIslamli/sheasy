package app.sheasy.schedule;

import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Effective weekly working time (release-1 §6.9). Reused by PROFILE-05 (days off, conflicts) and BOOKING-01 (slots).
 */
@Service
public class ScheduleService {

    private final WorkingHoursRepository repository;

    ScheduleService(WorkingHoursRepository repository) {
        this.repository = repository;
    }

    /**
     * Working period of the weekday minus its breaks, sorted by start; empty for a non-working weekday. Ignores days
     * off (PROFILE-05). Example: {@code 10:00–19:00} with breaks {@code 13:00–14:00}, {@code 16:00–16:30} →
     * {@code [10:00–13:00, 14:00–16:00, 16:30–19:00]}.
     *
     * @param weekday 1 = Monday … 7 = Sunday
     */
    @Transactional(readOnly = true)
    public List<TimeRange> weeklyIntervals(UUID businessId, int weekday) {
        if (weekday < 1 || weekday > 7) {
            throw new IllegalArgumentException("weekday must be 1..7");
        }
        return repository.findDay(businessId, weekday).map(ScheduleService::intervalsOf).orElse(List.of());
    }

    static List<TimeRange> intervalsOf(DaySchedule day) {
        List<TimeRange> intervals = new ArrayList<>();
        LocalTime cursor = day.start();
        for (TimeRange pause : day.breaks()) {
            if (pause.start().isAfter(cursor)) {
                intervals.add(new TimeRange(cursor, pause.start()));
            }
            cursor = pause.end();
        }
        if (cursor.isBefore(day.end())) {
            intervals.add(new TimeRange(cursor, day.end()));
        }
        return intervals;
    }
}
