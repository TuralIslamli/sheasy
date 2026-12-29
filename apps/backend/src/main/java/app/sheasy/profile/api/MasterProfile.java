package app.sheasy.profile.api;

import app.sheasy.profile.MeView;
import app.sheasy.profile.Sector;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.ArraySchema;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import java.time.Instant;
import java.util.List;

/**
 * {@code MasterProfile}: the master's business (D-59). Nullable properties are always serialized ({@code null}); the
 * global {@code non_null} inclusion would drop them.
 */
@JsonInclude(JsonInclude.Include.ALWAYS)
public record MasterProfile(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, minLength = 2, maxLength = 60) String displayName,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, pattern = "^\\+994[0-9]{9}$") String contactPhone,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true, minLength = 5, maxLength = 200) String address,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"after_booking", "public"}) String addressVisibility,
        @NotNull @ArraySchema(maxItems = 13, uniqueItems = true) List<Sector> sectors,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String slug,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean slugCustomized,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, format = "uri") String publicUrl,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"Asia/Baku"}) String timezone,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, defaultValue = "true") boolean bookingEnabled,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"0", "5", "10", "15", "20", "30"}, defaultValue = "0") int bufferMinutes,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, nullable = true) Instant onboardingCompletedAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minimum = "0") long onlineBookingCount) {

    /** {@code publicUrl = scheme + WEB_DOMAIN + "/" + slug} (rule 9, D-47). Local dev (localhost, or a host with a port such as {@code 172.20.10.3:3000}) uses http. */
    static MasterProfile of(MeView.Business business, long onlineBookingCount, String webDomain) {
        String scheme = webDomain.startsWith("localhost") || webDomain.startsWith("127.0.0.1") || webDomain.contains(":") ? "http" : "https";
        return new MasterProfile(business.displayName(), business.contactPhone(), business.address(),
                business.addressVisibility(), business.sectors(), business.slug(),
                business.slugCustomized(), scheme + "://" + webDomain + "/" + business.slug(), business.timezone(),
                business.bookingEnabled(), business.bufferMinutes(), business.onboardingCompletedAt(), onlineBookingCount);
    }

    /** Name, phone and address are PII: never part of a log line through {@code toString()}. */
    @Override
    public String toString() {
        return "MasterProfile[***]";
    }
}
