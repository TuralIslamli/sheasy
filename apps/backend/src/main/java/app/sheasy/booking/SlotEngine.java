package app.sheasy.booking;

import app.sheasy.appointments.AppointmentService;
import app.sheasy.appointments.BusyTime;
import app.sheasy.config.TimeConfig;
import app.sheasy.schedule.ScheduleService;
import app.sheasy.schedule.TimeRange;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.temporal.ChronoUnit;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import java.util.UUID;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Free start times of a service (release-1 §6.12, BOOKING-01 rule 7). Constants are fixed in R1 (D-41). Reused by
 * BOOKING-02, which calls {@link #freeSlots} for one date inside its locked transaction.
 */
@Component
public class SlotEngine {

    static final Duration STEP = Duration.ofMinutes(15);
    static final Duration LEAD_TIME = Duration.ofMinutes(60);
    static final int HORIZON_DAYS = 30;

    private final ScheduleService schedule;
    private final AppointmentService appointments;

    SlotEngine(ScheduleService schedule, AppointmentService appointments) {
        this.schedule = schedule;
        this.appointments = appointments;
    }

    public static LocalDate today(Instant now) {
        return LocalDate.ofInstant(now, TimeConfig.BUSINESS_ZONE);
    }

    /** Last bookable local date: today + 30. */
    public static LocalDate horizonEnd(Instant now) {
        return today(now).plusDays(HORIZON_DAYS);
    }

    /**
     * Free start times for every date of {@code [from, to]} (every date is a key, in order). Only the dates inside the
     * horizon are read, so any range costs at most four queries: week, special days, days off, appointments.
     */
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Map<LocalDate, List<Instant>> freeSlots(UUID businessId, int durationMinutes, int bufferMinutes,
                                                   LocalDate from, LocalDate to, Instant now) {
        LocalDate first = from.isBefore(today(now)) ? today(now) : from;
        LocalDate last = to.isAfter(horizonEnd(now)) ? horizonEnd(now) : to;
        Map<LocalDate, List<TimeRange>> intervals = Map.of();
        List<BusyTime> busy = List.of();
        if (!first.isAfter(last)) {
            intervals = schedule.effectiveIntervals(businessId, first, last);
            // D-80: an appointment just outside the range still blocks its edges through the buffer.
            Duration buffer = Duration.ofMinutes(bufferMinutes);
            busy = appointments.busy(businessId, startOf(first).minus(buffer), startOf(last.plusDays(1)).plus(buffer));
        }
        Map<LocalDate, List<Instant>> result = new LinkedHashMap<>();
        // from.plusDays(i), not a running date + 1: to may be the last representable date.
        for (long i = 0; i <= ChronoUnit.DAYS.between(from, to); i++) {
            LocalDate date = from.plusDays(i);
            result.put(date, free(date, intervals.getOrDefault(date, List.of()), durationMinutes, bufferMinutes, busy, now));
        }
        return result;
    }

    /**
     * Steps 1 and 4–7 for one local date; {@code intervals} are its effective working intervals (steps 2–3,
     * {@link ScheduleService#effectiveIntervals}). Breaks get no buffer: they are gaps between intervals, not appointments.
     */
    static List<Instant> free(LocalDate date, List<TimeRange> intervals, int durationMinutes, int bufferMinutes,
                              List<BusyTime> busy, Instant now) {
        LocalDate today = today(now);
        if (date.isBefore(today) || date.isAfter(today.plusDays(HORIZON_DAYS))) {
            return List.of();
        }
        Duration duration = Duration.ofMinutes(durationMinutes);
        Duration buffer = Duration.ofMinutes(bufferMinutes);
        // D-80: appointments that intersect day D together with their buffer (yesterday 23:00–23:50 + 30 blocks 00:00–00:20).
        Instant dayStart = startOf(date).minus(buffer);
        Instant dayEnd = startOf(date.plusDays(1)).plus(buffer);
        List<BusyTime> blocking = busy.stream()
                .filter(a -> a.startsAt().isBefore(dayEnd) && dayStart.isBefore(a.endsAt())).toList();
        Instant earliest = now.plus(LEAD_TIME);
        TreeSet<Instant> free = new TreeSet<>();
        for (TimeRange interval : intervals) {
            Instant end = at(date, interval.end());
            for (Instant t = at(date, interval.start()); !t.plus(duration).isAfter(end); t = t.plus(STEP)) {
                Instant start = t;
                boolean blocked = blocking.stream().anyMatch(a ->
                        start.isBefore(a.endsAt().plus(buffer)) && a.startsAt().isBefore(start.plus(duration).plus(buffer)));
                if (!start.isBefore(earliest) && !blocked) {
                    free.add(start);
                }
            }
        }
        return List.copyOf(free);
    }

    private static Instant at(LocalDate date, LocalTime time) {
        return date.atTime(time).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }

    private static Instant startOf(LocalDate date) {
        return date.atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant();
    }
}
