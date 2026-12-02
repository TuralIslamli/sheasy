package app.sheasy.appointments.api;

import app.sheasy.clients.AppointmentView;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** Body of {@code GET /v1/appointments} (specs/api.openapi.yaml 0.5.0): {@code items} only, no paging. */
@Schema(name = "AppointmentList")
public record AppointmentListResponse(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<AppointmentResponse> items) {

    static AppointmentListResponse of(List<AppointmentView> views) {
        return new AppointmentListResponse(views.stream().map(AppointmentResponse::of).toList());
    }

    /** Names, phones and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "AppointmentListResponse[***]";
    }
}
