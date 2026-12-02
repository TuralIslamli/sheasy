package app.sheasy.booking;

import java.util.UUID;

/**
 * Spring application event {@code booking.created}, published after the booking transaction committed (BOOKING-02 flow
 * step 3); NOTIFY-02 sends the push from it. Ids only, no client data.
 */
public record BookingCreated(UUID businessId, UUID appointmentId) {
}
