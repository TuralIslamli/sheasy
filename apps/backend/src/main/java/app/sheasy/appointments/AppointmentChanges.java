package app.sheasy.appointments;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/**
 * Validated {@code PATCH /v1/appointments/{id}}. {@code null} = not sent. {@code serviceId} and {@code notes} sent as
 * {@code null} clear the value, so the {@code set*} flags tell «sent as null» from «not sent».
 */
public record AppointmentChanges(UUID clientId, boolean setService, UUID serviceId, String serviceName,
                                 Integer durationMinutes, BigDecimal priceAmount, Instant startsAt, boolean setNotes,
                                 String notes, boolean allowOverlap) {

    /** Notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "AppointmentChanges[***]";
    }
}
