package app.sheasy.appointments.api;

import app.sheasy.clients.AppointmentView;
import app.sheasy.clients.Paged;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** {@code AppointmentPage} of specs/api.openapi.yaml 0.5.0. */
@Schema(name = "AppointmentPage")
public record AppointmentPageResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<AppointmentResponse> items,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int page,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int size,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int totalItems) {

    public static AppointmentPageResponse of(Paged<AppointmentView> paged) {
        return new AppointmentPageResponse(paged.items().stream().map(AppointmentResponse::of).toList(), paged.page(),
                paged.size(), paged.totalItems());
    }
}
