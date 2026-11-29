package app.sheasy.schedule;

import java.time.LocalTime;
import java.util.List;

/**
 * One working weekday: the working period and its breaks sorted by start (data-models §6.1–6.2). A non-working weekday
 * has no {@code DaySchedule}. {@code weekday} 1 = Monday … 7 = Sunday.
 */
public record DaySchedule(int weekday, LocalTime start, LocalTime end, List<TimeRange> breaks) {
}
