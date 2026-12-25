package app.sheasy.appointments.api;

import app.sheasy.appointments.AppointmentStatus;
import app.sheasy.appointments.FieldErrors;
import app.sheasy.common.error.ApiException;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import java.math.BigDecimal;

/**
 * {@code ChangeStatusRequest}. {@code priceAmount}: with {@code completed} the price actually paid (Tural 22.12, AUD-02),
 * with {@code scheduled} the price that undo restores (FB-13b).
 */
public record ChangeStatusRequest(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) @NotNull AppointmentStatus status,
                                  @Schema(pattern = AppointmentRequest.MONEY, example = "35.00",
                                          description = "Optional, replaces priceAmount. Accepted with status completed (the price "
                                                  + "actually paid) and scheduled (the price that undo restores). With "
                                                  + "cancelled or no_show → 400 VALIDATION_ERROR {field: priceAmount, code: format}.")
                                  String priceAmount) {

    /** @throws ApiException {@code 400 VALIDATION_ERROR} for a malformed price or a price with {@code cancelled} or {@code no_show} */
    BigDecimal validPrice() {
        if (priceAmount == null) {
            return null;
        }
        FieldErrors errors = new FieldErrors();
        if (status != AppointmentStatus.completed && status != AppointmentStatus.scheduled) {
            errors.add("priceAmount", "format");
            throw errors.toException();
        }
        BigDecimal price = AppointmentRequest.money(priceAmount, errors);
        if (price == null) {
            throw errors.toException();
        }
        return price;
    }
}
