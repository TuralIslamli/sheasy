package app.sheasy.profile;

import java.util.List;

/**
 * Validated and normalized {@code PATCH /v1/me/profile}. A field that was absent from the request is "unchanged":
 * {@code setDisplayName} / {@code setContactPhone} tell it apart from an explicit clear ({@code null}); {@code sectors},
 * {@code bookingEnabled} and {@code bufferMinutes} are {@code null} when unchanged.
 */
public record ProfileChanges(boolean setDisplayName, String displayName, boolean setContactPhone, String contactPhone,
                             List<Sector> sectors, Boolean bookingEnabled, Integer bufferMinutes, boolean completeOnboarding) {

    /** Name and phone are PII: never part of a log line through {@code toString()}. */
    @Override
    public String toString() {
        return "ProfileChanges[***]";
    }
}
