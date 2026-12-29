package app.sheasy.booking;

import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/**
 * {@code PublicBookingConfirmation} (BOOKING-02 rule 15). No cancel or reschedule link or token (D-44): the client calls
 * {@code master.phoneNumber}. Also the value replayed from {@code idem:booking:{key}}.
 */
public record PublicBookingConfirmation(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "Equals the appointment id.") UUID bookingId,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"confirmed"}) String status,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Master master,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String serviceName,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int durationMinutes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\d{1,5}(\\.\\d{1,2})?$", example = "30.00") String priceAmount,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"AZN"}) String currency,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant startsAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant endsAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) LocalDate localDate,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, example = "14:30") String localTime,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String clientName) {

    /** Client name, master phone and address are PII: never printed. */
    @Override
    public String toString() {
        return "PublicBookingConfirmation[***]";
    }

    @Schema(name = "PublicBookingMaster")
    @JsonInclude(JsonInclude.Include.ALWAYS)
    public record Master(
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String displayName,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\+994[0-9]{9}$", example = "+994501234567") String phoneNumber,
            @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true) String address) {

        @Override
        public String toString() {
            return "Master[***]";
        }
    }
}
