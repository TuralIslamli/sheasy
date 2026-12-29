package app.sheasy.services;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/** One non-deleted row of {@code services} (data-models §7). {@code priceAmount} always has scale 2. */
public record ServiceView(UUID id, String name, int durationMinutes, BigDecimal priceAmount, boolean active,
                          boolean publicVisible, Instant createdAt, Instant updatedAt) {

    /** Shown and bookable on the public booking page (D-107). */
    public boolean isPublic() {
        return active && publicVisible;
    }
}
