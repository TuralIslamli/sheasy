package app.sheasy.clients;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/** One appointment with the client's name and phone (data-models §9); all three client values are {@code null} after CLIENT-02. */
public record AppointmentView(UUID id, UUID clientId, String clientName, String clientPhone, UUID serviceId,
                              String serviceName, int durationMinutes, BigDecimal priceAmount, Instant startsAt,
                              Instant endsAt, String status, String source, String bookedName, String notes,
                              Instant createdAt, Instant updatedAt, boolean unseen) {

    /** Names, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "AppointmentView[***]";
    }
}
