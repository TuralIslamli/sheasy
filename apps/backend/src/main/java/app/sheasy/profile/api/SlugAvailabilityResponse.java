package app.sheasy.profile.api;

import app.sheasy.profile.SlugService;
import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;

/** {@code SlugAvailabilityResponse}; {@code reason} is always serialized ({@code null} when available). */
@JsonInclude(JsonInclude.Include.ALWAYS)
public record SlugAvailabilityResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "Normalized (lower-cased) input.") String slug,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean available,
        @Schema(nullable = true) SlugService.Unavailable reason) {

    static SlugAvailabilityResponse of(String slug, SlugService.Unavailable reason) {
        return new SlugAvailabilityResponse(slug, reason == null, reason);
    }
}
