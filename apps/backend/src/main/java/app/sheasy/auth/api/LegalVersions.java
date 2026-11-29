package app.sheasy.auth.api;

import io.swagger.v3.oas.annotations.media.Schema;

/** {@code LegalVersions}. */
public record LegalVersions(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\d{4}-\\d{2}-\\d{2}$") String termsVersion,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\d{4}-\\d{2}-\\d{2}$") String privacyPolicyVersion) {
}
