package app.sheasy.schedule;

import java.time.Instant;
import java.time.LocalDate;

/** Working hours of one local date (Asia/Baku) that replace the weekly hours (FB-10, data-models §6.4–6.5). */
public record SpecialDayView(LocalDate date, DaySchedule hours, Instant createdAt, Instant updatedAt) {
}
