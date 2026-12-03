package app.sheasy.profile.api;

import app.sheasy.auth.api.AuthTokensResponse;
import io.swagger.v3.oas.annotations.media.Schema;

/** {@code EmailChangeConfirmResponse}. */
public record EmailChangeConfirmResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) MeResponse me,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) AuthTokensResponse tokens) {

    @Override
    public String toString() {
        return "EmailChangeConfirmResponse[***]";
    }
}
