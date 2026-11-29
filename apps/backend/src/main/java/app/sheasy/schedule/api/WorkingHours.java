package app.sheasy.schedule.api;

import app.sheasy.schedule.DaySchedule;
import app.sheasy.schedule.TimeRange;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

/** {@code WorkingHours}: request (weekdays may be missing) and response (always 7 weekdays sorted). */
public record WorkingHours(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) @NotNull @Size(max = 7) List<@NotNull @Valid WorkingDay> days) {

    private static final DateTimeFormatter HH_MM = DateTimeFormatter.ofPattern("HH:mm");

    /** The normalized week: weekdays 1–7, absent ones non-working ({@code isWorking=false}, null times, no breaks). */
    public static WorkingHours of(List<DaySchedule> working) {
        Map<Integer, DaySchedule> byWeekday = working.stream().collect(Collectors.toMap(DaySchedule::weekday, Function.identity()));
        List<WorkingDay> days = new ArrayList<>(7);
        for (int weekday = 1; weekday <= 7; weekday++) {
            DaySchedule day = byWeekday.get(weekday);
            days.add(day == null
                    ? new WorkingDay(weekday, false, null, null, List.of())
                    : new WorkingDay(weekday, true, HH_MM.format(day.start()), HH_MM.format(day.end()),
                            day.breaks().stream().map(WorkingHours::toDto).toList()));
        }
        return new WorkingHours(days);
    }

    private static WorkingBreak toDto(TimeRange pause) {
        return new WorkingBreak(HH_MM.format(pause.start()), HH_MM.format(pause.end()));
    }
}
