package app.sheasy.schedule.api;

import app.sheasy.schedule.DayOffView;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

/** {@code DayOff} of specs/api.openapi.yaml 0.5.0. */
@Schema(name = "DayOff")
@JsonInclude(JsonInclude.Include.ALWAYS)
public record DayOffResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate startDate,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "Inclusive; equals startDate for a single day.") LocalDate endDate,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, maxLength = 60) String label,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant updatedAt) {

    static DayOffResponse of(DayOffView view) {
        return new DayOffResponse(view.id(), view.startDate(), view.endDate(), view.label(), view.createdAt(), view.updatedAt());
    }

    /** The label is never logged (PROFILE-05 rule 3). */
    @Override
    public String toString() {
        return "DayOffResponse[***]";
    }

    /** {@code {items: [DayOff]}}. */
    @Schema(name = "DayOffListResponse")
    public record ListResponse(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<DayOffResponse> items) {

        @Override
        public String toString() {
            return "ListResponse[***]";
        }
    }
}
