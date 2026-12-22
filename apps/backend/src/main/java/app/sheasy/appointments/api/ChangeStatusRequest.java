package app.sheasy.appointments.api;

import app.sheasy.appointments.AppointmentStatus;
import app.sheasy.appointments.FieldErrors;
import app.sheasy.common.error.ApiException;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import java.math.BigDecimal;

/** {@code ChangeStatusRequest}. {@code priceAmount}: the final price, only with {@code completed} (Tural 22.12, AUD-02). */
public record ChangeStatusRequest(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) @NotNull AppointmentStatus status,
                                  @Schema(pattern = AppointmentRequest.MONEY, example = "35.00",
                                          description = "Optional, only with status completed: the price actually paid "
                                                  + "(replaces priceAmount). With another status → 400 VALIDATION_ERROR "
                                                  + "{field: priceAmount, code: format}.")
                                  String priceAmount) {

    /** @throws ApiException {@code 400 VALIDATION_ERROR} for a malformed price or a price with a status other than completed */
    BigDecimal validPrice() {
        if (priceAmount == null) {
            return null;
        }
        FieldErrors errors = new FieldErrors();
        if (status != AppointmentStatus.completed) {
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
