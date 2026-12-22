package app.sheasy.services.api;

import app.sheasy.services.ServiceView;
import com.fasterxml.jackson.annotation.JsonProperty;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

/** {@code Service} of specs/api.openapi.yaml 0.6.0. {@code priceAmount} always has 2 decimals; {@code currency} is always AZN. */
@Schema(name = "Service")
public record ServiceResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minLength = 1, maxLength = 60) String name,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minimum = "15", maximum = "480", multipleOf = 5) int durationMinutes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = ServiceRequest.MONEY, example = "30.00") String priceAmount,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"AZN"}) String currency,
        @JsonProperty("isActive") @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean isActive,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean publicVisible,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant updatedAt) {

    static ServiceResponse of(ServiceView view) {
        return new ServiceResponse(view.id(), view.name(), view.durationMinutes(), view.priceAmount().toPlainString(), "AZN",
                view.active(), view.publicVisible(), view.createdAt(), view.updatedAt());
    }
}
