package app.sheasy.schedule.api;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

/** {@code WorkingBreak}: one break inside a working day, {@code HH:mm}. */
public record WorkingBreak(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "13:00") @NotNull @Pattern(regexp = WorkingDay.TIME) String start,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "14:00") @NotNull @Pattern(regexp = WorkingDay.TIME) String end) {
}
