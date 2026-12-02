package app.sheasy.booking.api;

import app.sheasy.config.TimeConfig;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/** {@code PublicSlotsResponse}: one day per requested date; a day never says why it has no slots (rule 12). */
public record PublicSlotsResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID serviceId,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"Asia/Baku"}) String timezone,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate horizonEndDate,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<PublicSlotsDay> days) {

    private static final DateTimeFormatter HH_MM = DateTimeFormatter.ofPattern("HH:mm").withZone(TimeConfig.BUSINESS_ZONE);

    static PublicSlotsResponse of(UUID serviceId, LocalDate horizonEndDate, Map<LocalDate, List<Instant>> free) {
        List<PublicSlotsDay> days = free.entrySet().stream().map(day -> new PublicSlotsDay(day.getKey(),
                day.getValue().stream().map(t -> new PublicSlot(t, HH_MM.format(t))).toList())).toList();
        return new PublicSlotsResponse(serviceId, "Asia/Baku", horizonEndDate, days);
    }

    public record PublicSlotsDay(
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate date,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<PublicSlot> slots) {
    }

    public record PublicSlot(
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "2026-12-02T06:00:00Z") Instant startsAt,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "10:00") String localTime) {
    }
}
