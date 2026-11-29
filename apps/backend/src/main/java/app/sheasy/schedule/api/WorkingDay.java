package app.sheasy.schedule.api;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import io.swagger.v3.oas.annotations.media.ArraySchema;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.List;

/**
 * {@code WorkingDay}. {@code start} and {@code end} are always serialized, {@code null} on a non-working day (the global
 * {@code non_null} inclusion would drop them). Rules that need more than one field are checked by
 * {@link WorkingHoursValidator} ({@code WORKING_HOURS_INVALID}); here only the shape ({@code VALIDATION_ERROR}).
 */
@JsonInclude(JsonInclude.Include.ALWAYS)
public record WorkingDay(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "1 = Monday … 7 = Sunday")
        @NotNull @Min(1) @Max(7) Integer weekday,
        @JsonProperty("isWorking") @Schema(requiredMode = Schema.RequiredMode.REQUIRED) @NotNull Boolean isWorking,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, example = "10:00") @Pattern(regexp = TIME) String start,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, example = "19:00") @Pattern(regexp = TIME) String end,
        // maxItems 3 is documented but not validated here: 4 breaks are WORKING_HOURS_INVALID too_many_breaks (task rule 5).
        @ArraySchema(maxItems = 3) @NotNull List<@NotNull @Valid WorkingBreak> breaks) {

    /** {@code LocalTime} of the spec: {@code HH:mm}. */
    static final String TIME = "^([01][0-9]|2[0-3]):[0-5][0-9]$";
}
