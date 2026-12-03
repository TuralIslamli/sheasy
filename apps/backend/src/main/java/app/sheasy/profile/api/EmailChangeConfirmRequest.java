package app.sheasy.profile.api;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;

/** {@code EmailChangeConfirmRequest}. The code and the refresh token are never logged. */
public record EmailChangeConfirmRequest(
        @NotNull UUID challengeId,
        @NotNull @Pattern(regexp = "^[0-9]{6}$") String code,
        @NotNull String refreshToken,
        @Schema(nullable = true) UUID deviceId) {

    @Override
    public String toString() {
        return "EmailChangeConfirmRequest[" + challengeId + "]";
    }
}
