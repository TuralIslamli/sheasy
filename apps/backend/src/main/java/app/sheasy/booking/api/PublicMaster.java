package app.sheasy.booking.api;

import app.sheasy.profile.PublicProfile;
import app.sheasy.profile.Sector;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/**
 * {@code PublicMaster} (BOOKING-01 rule 3): nothing else, never the phone, ids of users, clients, breaks or days off.
 * {@code displayName} is always serialized ({@code null} only when not bookable).
 */
@JsonInclude(JsonInclude.Include.ALWAYS)
public record PublicMaster(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String slug,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true) String displayName,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<Sector> sectors,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"Asia/Baku"}) String timezone,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, description = "Only when addressVisibility = public and bookingAvailable.") String address,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean bookingAvailable,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean captchaRequired,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<PublicService> services) {

    static PublicMaster of(PublicProfile profile, boolean captchaRequired, List<PublicService> services) {
        return new PublicMaster(profile.slug(), profile.displayName(), profile.sectors(), "Asia/Baku",
                profile.addressPublic() && profile.bookingAvailable() ? profile.address() : null, profile.bookingAvailable(),
                captchaRequired, profile.bookingAvailable() ? services : List.of());
    }

    /** Name and address are PII: never part of a log line through {@code toString()}. */
    @Override
    public String toString() {
        return "PublicMaster[***]";
    }
}
