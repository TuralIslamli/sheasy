package app.sheasy.auth.api;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.UUID;

/** {@code OtpChallengeResponse}. */
public record OtpChallengeResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID challengeId,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) long expiresInSeconds,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) long resendAvailableInSeconds) {
}
