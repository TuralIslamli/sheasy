package app.sheasy.notify;

import java.time.Instant;
import java.util.UUID;

/** One push about a new online booking to one device (push-matrix, {@code booking.created} payload). */
record PushMessage(String token, String title, String body, UUID appointmentId, Instant expiresAt) {

    /** Token, client name and service name never printed (SECURITY.md). */
    @Override
    public String toString() {
        return "PushMessage[***]";
    }
}
