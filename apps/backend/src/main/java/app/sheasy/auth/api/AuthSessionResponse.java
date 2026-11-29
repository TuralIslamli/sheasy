package app.sheasy.auth.api;

import app.sheasy.auth.SessionService;
import com.fasterxml.jackson.annotation.JsonProperty;
import io.swagger.v3.oas.annotations.media.Schema;

/** {@code AuthSessionResponse} = {@code AuthTokensResponse} + {@code isNewUser}. */
public record AuthSessionResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String accessToken,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) String refreshToken,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"Bearer"}) String tokenType,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) long expiresInSeconds,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) long refreshExpiresInSeconds,
        @JsonProperty("isNewUser") @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean isNewUser) {

    public static AuthSessionResponse of(SessionService.Tokens tokens, boolean isNewUser) {
        return new AuthSessionResponse(tokens.accessToken(), tokens.refreshToken(), "Bearer", tokens.expiresInSeconds(),
                tokens.refreshExpiresInSeconds(), isNewUser);
    }

    @Override
    public String toString() {
        return "AuthSessionResponse[***]";
    }
}
