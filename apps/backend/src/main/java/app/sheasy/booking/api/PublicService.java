package app.sheasy.booking.api;

import app.sheasy.services.ServiceView;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.UUID;

/** {@code PublicService}: an active, publicly visible, not deleted service. {@code priceAmount} has 2 decimals; currency is always AZN. */
public record PublicService(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String name,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int durationMinutes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\d{1,5}(\\.\\d{1,2})?$", example = "30.00") String priceAmount,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"AZN"}) String currency) {

    static PublicService of(ServiceView view) {
        return new PublicService(view.id(), view.name(), view.durationMinutes(), view.priceAmount().toPlainString(), "AZN");
    }
}
