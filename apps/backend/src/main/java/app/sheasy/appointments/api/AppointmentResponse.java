package app.sheasy.appointments.api;

import app.sheasy.clients.AppointmentView;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

/** {@code Appointment} of specs/api.openapi.yaml 0.5.0, as listed in a client's history. */
@Schema(name = "Appointment")
@JsonInclude(JsonInclude.Include.ALWAYS)
public record AppointmentResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) ClientRef client,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true) UUID serviceId,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, maxLength = 60) String serviceName,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minimum = "5", maximum = "720") int durationMinutes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\d{1,5}(\\.\\d{1,2})?$", example = "30.00") String priceAmount,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"AZN"}) String currency,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant startsAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant endsAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"scheduled", "completed", "cancelled", "no_show"}) String status,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"manual", "online"}) String source,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, description = "Name entered by the client online, only if it differs from client.name. null after the client is deleted (CLIENT-02).") String bookedName,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, maxLength = 500) String notes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant updatedAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "`true` = online booking that the master has not seen yet, any status and time (BOOK-04). Always `false` for `source: manual`.") boolean unseen) {

    /** {@code ClientRef}. */
    @Schema(name = "ClientRef")
    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record ClientRef(
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String name,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, pattern = "^\\+994[0-9]{9}$") String phoneNumber) {

        /** {@code null} for an appointment whose client was deleted (CLIENT-02). */
        public static ClientRef of(UUID id, String name, String phoneNumber) {
            return id == null ? null : new ClientRef(id, name, phoneNumber);
        }

        /** Name and phone are PII (SECURITY.md): never printed. */
        @Override
        public String toString() {
            return "ClientRef[***]";
        }
    }

    public static AppointmentResponse of(AppointmentView view) {
        return new AppointmentResponse(view.id(), ClientRef.of(view.clientId(), view.clientName(), view.clientPhone()),
                view.serviceId(), view.serviceName(), view.durationMinutes(), view.priceAmount().toPlainString(), "AZN",
                view.startsAt(), view.endsAt(), view.status(), view.source(), view.bookedName(), view.notes(),
                view.createdAt(), view.updatedAt(), view.unseen());
    }

    /** Names, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "AppointmentResponse[***]";
    }
}
