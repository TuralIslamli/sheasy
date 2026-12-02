package app.sheasy.clients.api;

import app.sheasy.clients.ClientView;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

/** {@code Client} of specs/api.openapi.yaml 0.5.0. Nullable properties are always serialized ({@code null}). */
@Schema(name = "Client")
@JsonInclude(JsonInclude.Include.ALWAYS)
public record ClientResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minLength = 2, maxLength = 60) String name,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, pattern = "^\\+994[0-9]{9}$") String phoneNumber,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, maxLength = 1000) String notes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "Number of completed appointments.") int visitsCount,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true) Instant lastVisitAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true) Instant nextAppointmentAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\d{1,5}(\\.\\d{1,2})?$", example = "30.00") String totalSpentAmount,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"AZN"}) String currency,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant updatedAt) {

    static ClientResponse of(ClientView view) {
        return new ClientResponse(view.id(), view.name(), view.phoneNumber(), view.notes(), view.visitsCount(),
                view.lastVisitAt(), view.nextAppointmentAt(), view.totalSpentAmount().toPlainString(), "AZN",
                view.createdAt(), view.updatedAt());
    }

    /** Name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "ClientResponse[***]";
    }
}
