package app.sheasy.schedule;

import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Effective working time of a date: day off → special day (FB-10) → weekday (release-1 §6.9). Reused by PROFILE-05 (days
 * off, conflicts) and BOOKING-01 (slots).
 */
@Service
public class ScheduleService {

    private final WorkingHoursRepository repository;
    private final DayOffRepository daysOff;
    private final SpecialDayRepository specialDays;

    ScheduleService(WorkingHoursRepository repository, DayOffRepository daysOff, SpecialDayRepository specialDays) {
        this.repository = repository;
        this.daysOff = daysOff;
        this.specialDays = specialDays;
    }

    /**
     * PROFILE-05 rule 11, the input of the slot engine (BOOKING-01): {@code []} if {@code date} (local, Asia/Baku) is
     * inside a day off, else the intervals of its special day, else {@link #weeklyIntervals} of its weekday.
     */
    @Transactional(readOnly = true)
    public List<TimeRange> effectiveIntervals(UUID businessId, LocalDate date) {
        if (daysOff.covers(businessId, date)) {
            return List.of();
        }
        return specialDays.list(businessId, date, date).stream().findFirst().map(day -> intervalsOf(day.hours()))
                .orElseGet(() -> weeklyIntervals(businessId, date.getDayOfWeek().getValue()));
    }

    /**
     * {@link #effectiveIntervals(UUID, LocalDate)} for every date of {@code [from, to]} (keys in date order) in three
     * queries: the week, the special days of the range and the days off that end on or after {@code from} (at most 100,
     * PROFILE-05 rule 4).
     */
    @Transactional(readOnly = true)
    public Map<LocalDate, List<TimeRange>> effectiveIntervals(UUID businessId, LocalDate from, LocalDate to) {
        Map<Integer, List<TimeRange>> week = new HashMap<>();
        repository.findWeek(businessId).forEach(day -> week.put(day.weekday(), intervalsOf(day)));
        List<DayOffView> ranges = daysOff.listCurrent(businessId, from);
        Map<LocalDate, List<TimeRange>> special = specialIntervals(specialDays, businessId, from, to);
        Map<LocalDate, List<TimeRange>> result = new LinkedHashMap<>();
        for (LocalDate date = from; !date.isAfter(to); date = date.plusDays(1)) {
            LocalDate day = date;
            boolean off = ranges.stream().anyMatch(range -> !day.isBefore(range.startDate()) && !day.isAfter(range.endDate()));
            List<TimeRange> weekly = week.getOrDefault(date.getDayOfWeek().getValue(), List.of());
            result.put(date, off ? List.of() : special.getOrDefault(date, weekly));
        }
        return result;
    }

    static Map<LocalDate, List<TimeRange>> specialIntervals(SpecialDayRepository specialDays, UUID businessId, LocalDate from,
                                                            LocalDate to) {
        return specialDays.list(businessId, from, to).stream()
                .collect(Collectors.toMap(SpecialDayView::date, day -> intervalsOf(day.hours())));
    }

    /**
     * Working period of the weekday minus its breaks, sorted by start; empty for a non-working weekday. Ignores days
     * off and special days: see {@link #effectiveIntervals}. Example: {@code 10:00–19:00} with breaks {@code 13:00–14:00},
     * {@code 16:00–16:30} → {@code [10:00–13:00, 14:00–16:00, 16:30–19:00]}.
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
