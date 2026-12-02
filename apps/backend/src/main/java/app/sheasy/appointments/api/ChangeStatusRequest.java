package app.sheasy.appointments.api;

import app.sheasy.appointments.AppointmentStatus;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;

/** {@code ChangeStatusRequest}. */
public record ChangeStatusRequest(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) @NotNull AppointmentStatus status) {
}
