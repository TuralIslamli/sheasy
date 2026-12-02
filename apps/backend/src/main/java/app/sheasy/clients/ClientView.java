package app.sheasy.clients;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/** One row of {@code clients} with its derived fields (CLIENT-01 rule 6). {@code totalSpentAmount} always has scale 2. */
public record ClientView(UUID id, String name, String phoneNumber, String notes, int visitsCount, Instant lastVisitAt,
                         Instant nextAppointmentAt, BigDecimal totalSpentAmount, Instant createdAt, Instant updatedAt) {

    /** Name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "ClientView[***]";
    }
}
