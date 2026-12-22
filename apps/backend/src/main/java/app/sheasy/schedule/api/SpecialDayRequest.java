package app.sheasy.schedule.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.common.error.ApiException;
import io.swagger.v3.oas.annotations.media.ArraySchema;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.Valid;
import jakarta.validation.Validator;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.List;

/** {@code SpecialDayRequest} (FB-10): the shape only; the hour rules are in {@link WorkingHoursValidator}. */
public record SpecialDayRequest(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "10:00") @NotNull @Pattern(regexp = WorkingDay.TIME) String start,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "17:00") @NotNull @Pattern(regexp = WorkingDay.TIME) String end,
        // maxItems 3 is documented but not validated here: 4 breaks are WORKING_HOURS_INVALID too_many_breaks.
        @ArraySchema(maxItems = 3) @NotNull List<@NotNull @Valid WorkingBreak> breaks) {

    /**
     * Called by the controller instead of {@code @Valid}: the date is checked before the body (rule 7).
     *
     * @throws ApiException {@code 400 VALIDATION_ERROR} with every invalid field
     */
    void checkShape(Validator validator) {
        FieldErrors errors = new FieldErrors();
        validator.validate(this).forEach(violation -> errors.add(
                violation.getPropertyPath().toString().replace(".<list element>", ""),
                violation.getConstraintDescriptor().getAnnotation() instanceof NotNull ? "required" : "pattern"));
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
    }
}
