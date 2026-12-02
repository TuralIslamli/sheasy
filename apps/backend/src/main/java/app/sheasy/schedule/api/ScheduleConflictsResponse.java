package app.sheasy.schedule.api;

import app.sheasy.appointments.api.AppointmentResponse.ClientRef;
import app.sheasy.appointments.ScheduledAppointment;
import app.sheasy.config.TimeConfig;
import app.sheasy.schedule.ScheduleConflicts;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.UUID;

/** {@code ScheduleConflictsResponse} of specs/api.openapi.yaml 0.5.0. */
@Schema(name = "ScheduleConflictsResponse")
public record ScheduleConflictsResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate from,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate to,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minimum = "0", description = "Number of all conflicts in the range.") int total,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<Item> items) {

    private static final DateTimeFormatter HH_MM = DateTimeFormatter.ofPattern("HH:mm");

    static ScheduleConflictsResponse of(ScheduleConflicts conflicts) {
        return new ScheduleConflictsResponse(conflicts.from(), conflicts.to(), conflicts.total(),
                conflicts.items().stream().map(Item::of).toList());
    }

    /** Items carry client names and phones (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "ScheduleConflictsResponse[***]";
    }

    /** {@code ScheduleConflict}. */
    @Schema(name = "ScheduleConflict")
    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record Item(
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID appointmentId,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant startsAt,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant endsAt,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate localDate,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "14:30") String localTime,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String serviceName,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"manual", "online"}) String source,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) ClientRef client,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"day_off", "outside_working_hours"}) String reason) {

        static Item of(ScheduleConflicts.Conflict conflict) {
            ScheduledAppointment a = conflict.appointment();
            ZonedDateTime local = a.startsAt().atZone(TimeConfig.BUSINESS_ZONE);
            return new Item(a.id(), a.startsAt(), a.endsAt(), local.toLocalDate(), local.format(HH_MM), a.serviceName(), a.source(),
                    new ClientRef(a.clientId(), a.clientName(), a.clientPhone()), conflict.reason());
        }

        /** Client name and phone (SECURITY.md): never printed. */
        @Override
        public String toString() {
            return "ScheduleConflict[***]";
        }
    }
}
