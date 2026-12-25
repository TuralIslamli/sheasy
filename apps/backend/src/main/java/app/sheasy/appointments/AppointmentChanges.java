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

    /** Only {@code priceAmount} was sent ({@code allowOverlap} aside): the one edit a completed appointment accepts (AUD-02). */
    public boolean onlyPrice() {
        return priceAmount != null && clientId == null && !setService && serviceName == null && durationMinutes == null
                && startsAt == null && !setNotes;
    }

    /** Notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "AppointmentChanges[***]";
    }
}
