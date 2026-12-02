package app.sheasy.appointments;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/**
 * Validated {@code POST /v1/appointments}. Exactly one of {@code clientId} and {@code clientName} is set; without
 * {@code serviceId} the name and the duration are set; {@code priceAmount == null} means «service price, else 0.00».
 */
public record NewAppointment(UUID clientId, String clientName, String clientPhone, UUID serviceId, String serviceName,
                             Integer durationMinutes, BigDecimal priceAmount, Instant startsAt, String notes,
                             boolean allowOverlap) {

    /** Client name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "NewAppointment[***]";
    }
}
