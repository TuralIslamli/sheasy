package app.sheasy.schedule;

import app.sheasy.appointments.AppointmentService;
import app.sheasy.appointments.FieldErrors;
import app.sheasy.appointments.ScheduledAppointment;
import app.sheasy.common.error.ApiException;
import app.sheasy.config.TimeConfig;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZonedDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Appointments that fall outside the current schedule (PROFILE-05 rules 12–14, D-49): shown only, never changed. Computed
 * on request from one snapshot (REPEATABLE READ) of the week, the special days, the days off and the scheduled
 * appointments, which are streamed: memory stays at 100 items whatever the number of appointments.
 */
@Service
public class ScheduleConflictService {

    static final int MAX_ITEMS = 100;
    private static final int MAX_DAYS = 365;

    private final WorkingHoursRepository workingHours;
    private final DayOffRepository daysOff;
    private final SpecialDayRepository specialDays;
    private final AppointmentService appointments;
    private final Clock clock;

    ScheduleConflictService(WorkingHoursRepository workingHours, DayOffRepository daysOff, SpecialDayRepository specialDays,
                            AppointmentService appointments, Clock clock) {
        this.workingHours = workingHours;
        this.daysOff = daysOff;
        this.specialDays = specialDays;
        this.appointments = appointments;
        this.clock = clock;
    }

    /**
     * @param from local date, {@code null} = today
     * @param to   local date inclusive, {@code null} = today + 365
     * @throws ApiException {@code 400 VALIDATION_ERROR} ({@code from < today}, {@code to < from}, {@code to − from > 365})
     */
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public ScheduleConflicts conflicts(UUID businessId, LocalDate from, LocalDate to) {
        Instant now = clock.instant();
        LocalDate today = LocalDate.ofInstant(now, TimeConfig.BUSINESS_ZONE);
        from = from == null ? today : from;
        to = to == null ? today.plusDays(MAX_DAYS) : to;
        if (from.isBefore(today)) {
            throw FieldErrors.invalid("from", "min");
        }
        // Same horizon as to; also keeps the date arithmetic below far from LocalDate.MAX (Leyla F-2).
        if (from.isAfter(today.plusDays(MAX_DAYS))) {
            throw FieldErrors.invalid("from", "max");
        }
        if (to.isBefore(from)) {
            throw FieldErrors.invalid("to", "min");
        }
        if (ChronoUnit.DAYS.between(from, to) > MAX_DAYS) {
            throw FieldErrors.invalid("to", "max");
        }
        Map<Integer, List<TimeRange>> week = workingHours.findWeek(businessId).stream()
                .collect(Collectors.toMap(DaySchedule::weekday, ScheduleService::intervalsOf));
        Map<LocalDate, List<TimeRange>> special = ScheduleService.specialIntervals(specialDays, businessId, from, to);
        // Every range that can cover a date ≥ from ≥ today has endDate ≥ today.
        List<DayOffView> ranges = daysOff.listCurrent(businessId, today);
        Instant start = from.atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant();
        Instant end = to.plusDays(1).atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant();
        // Streamed (Leyla F-1): only the first 100 conflicts are kept, the rest are counted.
        List<ScheduleConflicts.Conflict> items = new ArrayList<>();
        int[] total = {0};
        appointments.forEachScheduled(businessId, start.isAfter(now) ? start : now, end, appointment -> {
            String reason = reason(appointment, ranges, special, week);
            if (reason != null && total[0]++ < MAX_ITEMS) {
                items.add(new ScheduleConflicts.Conflict(appointment, reason));
            }
        });
        return new ScheduleConflicts(from, to, total[0], List.copyOf(items));
    }

    /** Rule 12: a day off wins over the hours, a special day (FB-10) over its weekday; {@code null} = no conflict. */
    private static String reason(ScheduledAppointment appointment, List<DayOffView> ranges,
                                 Map<LocalDate, List<TimeRange>> special, Map<Integer, List<TimeRange>> week) {
        ZonedDateTime starts = appointment.startsAt().atZone(TimeConfig.BUSINESS_ZONE);
        ZonedDateTime ends = appointment.endsAt().atZone(TimeConfig.BUSINESS_ZONE);
        LocalDate date = starts.toLocalDate();
        if (ranges.stream().anyMatch(range -> range.covers(date))) {
            return "day_off";
        }
        // A working period ends by 23:45, so an appointment that ends on another date is never inside it.
        List<TimeRange> weekly = week.getOrDefault(starts.getDayOfWeek().getValue(), List.of());
        boolean inside = ends.toLocalDate().equals(date) && special.getOrDefault(date, weekly).stream()
                .anyMatch(interval -> !starts.toLocalTime().isBefore(interval.start())
                        && !ends.toLocalTime().isAfter(interval.end()));
        return inside ? null : "outside_working_hours";
    }
}
