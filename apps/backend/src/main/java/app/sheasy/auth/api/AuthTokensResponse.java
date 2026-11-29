package app.sheasy.auth.api;

import app.sheasy.auth.SessionService;
import io.swagger.v3.oas.annotations.media.Schema;

/** {@code AuthTokensResponse}. */
public record AuthTokensResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String accessToken,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String refreshToken,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"Bearer"}) String tokenType,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) long expiresInSeconds,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) long refreshExpiresInSeconds) {

    public static AuthTokensResponse of(SessionService.Tokens tokens) {
        return new AuthTokensResponse(tokens.accessToken(), tokens.refreshToken(), "Bearer", tokens.expiresInSeconds(),
                tokens.refreshExpiresInSeconds());
    }

    @Override
    public String toString() {
        return "AuthTokensResponse[***]";
    }
}
