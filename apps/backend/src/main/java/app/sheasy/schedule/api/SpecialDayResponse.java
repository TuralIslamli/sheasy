package app.sheasy.schedule.api;

import app.sheasy.schedule.SpecialDayView;
import io.swagger.v3.oas.annotations.media.ArraySchema;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;

/** {@code SpecialDay} of specs/api.openapi.yaml 0.9.0. */
@Schema(name = "SpecialDay")
public record SpecialDayResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate date,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = WorkingDay.TIME, example = "10:00") String start,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = WorkingDay.TIME, example = "17:00") String end,
        @ArraySchema(maxItems = 3, arraySchema = @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "Sorted by start."))
        List<WorkingBreak> breaks,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant updatedAt) {

    static SpecialDayResponse of(SpecialDayView view) {
        return new SpecialDayResponse(view.date(), WorkingHours.HH_MM.format(view.hours().start()),
                WorkingHours.HH_MM.format(view.hours().end()), view.hours().breaks().stream().map(WorkingHours::toDto).toList(),
                view.createdAt(), view.updatedAt());
    }

    /** {@code {items: [SpecialDay]}}. */
    @Schema(name = "SpecialDayListResponse")
    public record ListResponse(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<SpecialDayResponse> items) {
    }
}
