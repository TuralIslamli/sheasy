package app.sheasy.profile;

import java.util.List;

/**
 * What the public master page may show (BOOKING-01 rule 3) plus the buffer for the slot engine and the contact phone for
 * the booking confirmation (BOOKING-02 rule 15; never on the public page). {@code address} (FB-11) is on the confirmation
 * always, on the public page only when {@code addressPublic} and {@code bookingAvailable}. {@code bookingAvailable} is the readiness of
 * PROFILE-01 rule 8 (D-62); days off do not affect it.
 */
public record PublicProfile(String slug, String displayName, List<Sector> sectors, int bufferMinutes, boolean bookingAvailable,
                            String contactPhone, String address, boolean addressPublic) {

    /** Name, phone and address are PII: never part of a log line through {@code toString()}. */
    @Override
    public String toString() {
        return "PublicProfile[***]";
    }
}
