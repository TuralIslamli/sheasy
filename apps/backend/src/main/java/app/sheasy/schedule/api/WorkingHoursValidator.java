package app.sheasy.schedule.api;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.schedule.DaySchedule;
import app.sheasy.schedule.TimeRange;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.http.HttpStatus;

/**
 * Business rules of {@code PUT /v1/me/working-hours} (PROFILE-03 rules 1–5, release-1 §6.9.1) and, through
 * {@link #validateHours}, of {@code PUT /v1/me/special-days/{date}} (FB-10 rules 5–6). The format of every time
 * ({@code HH:mm}) and the weekday range are already checked by Bean Validation ({@code VALIDATION_ERROR}), so parsing
 * cannot fail here. Check order per day: weekday duplicate → day off / hours required → grid → period → breaks
 * (count, then per break sorted by start: grid, start before end, inside the period, overlap with the previous break).
 */
final class WorkingHoursValidator {

    private static final LocalTime LAST_END = LocalTime.of(23, 45);
    private static final int MAX_BREAKS = 3;

    private WorkingHoursValidator() {
    }

    /** @return working days sorted by weekday, breaks sorted by start; non-working days are omitted */
    static List<DaySchedule> validate(List<WorkingDay> days) {
        Set<Integer> seen = new HashSet<>();
        Map<Integer, DaySchedule> working = new LinkedHashMap<>();
        for (WorkingDay day : days) {
            int weekday = day.weekday();
            if (!seen.add(weekday)) {
                throw invalid(weekday, "duplicate_weekday", null);
            }
            DaySchedule schedule = validateDay(day, weekday);
            if (schedule != null) {
                working.put(weekday, schedule);
            }
        }
        return working.values().stream().sorted(Comparator.comparingInt(DaySchedule::weekday)).toList();
    }

    private static DaySchedule validateDay(WorkingDay day, int weekday) {
        if (!day.isWorking()) {
            if (day.start() != null || day.end() != null || !day.breaks().isEmpty()) {
                throw invalid(weekday, "hours_on_day_off", null);
            }
            return null;
        }
        if (day.start() == null || day.end() == null) {
            throw invalid(weekday, "hours_required", null);
        }
        return validateHours(weekday, day.start(), day.end(), day.breaks());
    }

    /** Hours of one working day (a weekday or a special date); {@code weekday} goes into the error details. */
    static DaySchedule validateHours(int weekday, String startTime, String endTime, List<WorkingBreak> breaks) {
        LocalTime start = LocalTime.parse(startTime);
        LocalTime end = LocalTime.parse(endTime);
        if (!onGrid(start) || !onGrid(end)) {
            throw invalid(weekday, "not_on_grid", null);
        }
        if (!start.isBefore(end) || end.isAfter(LAST_END)) {
            throw invalid(weekday, "start_not_before_end", null);
        }
        if (breaks.size() > MAX_BREAKS) {
            throw invalid(weekday, "too_many_breaks", null);
        }
        return new DaySchedule(weekday, start, end, validateBreaks(breaks, weekday, start, end));
    }

    private static List<TimeRange> validateBreaks(List<WorkingBreak> breaks, int weekday, LocalTime start, LocalTime end) {
        List<TimeRange> sorted = breaks.stream()
                .map(pause -> new TimeRange(LocalTime.parse(pause.start()), LocalTime.parse(pause.end())))
                .sorted(Comparator.comparing(TimeRange::start))
                .toList();
        List<TimeRange> valid = new ArrayList<>();
        TimeRange previous = null;
        for (int index = 0; index < sorted.size(); index++) {
            TimeRange pause = sorted.get(index);
            if (!onGrid(pause.start()) || !onGrid(pause.end())) {
                throw invalid(weekday, "not_on_grid", index);
            }
            if (!pause.start().isBefore(pause.end())) {
                throw invalid(weekday, "break_start_not_before_end", index);
            }
            if (!start.isBefore(pause.start()) || !pause.end().isBefore(end)) {
                throw invalid(weekday, "break_outside_hours", index);
            }
            if (previous != null && previous.end().isAfter(pause.start())) {
                throw invalid(weekday, "break_overlap", index);
            }
            valid.add(pause);
            previous = pause;
        }
        return valid;
    }

    private static boolean onGrid(LocalTime time) {
        return time.getMinute() % 15 == 0;
    }

    private static ApiException invalid(int weekday, String reason, Integer breakIndex) {
        Map<String, Object> details = new LinkedHashMap<>();
        details.put("weekday", weekday);
        details.put("reason", reason);
        if (breakIndex != null) {
            details.put("breakIndex", breakIndex);
        }
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.WORKING_HOURS_INVALID, "Working hours are invalid", details);
    }
}
