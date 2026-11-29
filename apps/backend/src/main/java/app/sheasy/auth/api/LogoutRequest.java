package app.sheasy.auth.api;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import java.util.UUID;

/** {@code LogoutRequest}. The token is never logged. */
public record LogoutRequest(@NotNull String refreshToken, @Schema(nullable = true) UUID deviceId) {

    @Override
    public String toString() {
        return "LogoutRequest[***]";
    }
}
