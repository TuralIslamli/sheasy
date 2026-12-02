package app.sheasy.clients;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/** One appointment of a client's history with the client's name and phone (data-models §9). */
public record AppointmentView(UUID id, UUID clientId, String clientName, String clientPhone, UUID serviceId,
                              String serviceName, int durationMinutes, BigDecimal priceAmount, Instant startsAt,
                              Instant endsAt, String status, String source, String bookedName, String notes,
                              Instant createdAt, Instant updatedAt) {

    /** Names, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "AppointmentView[***]";
    }
}
