package app.sheasy.auth.api;

import jakarta.validation.constraints.NotNull;

/** {@code RefreshRequest}. The token is never logged. */
public record RefreshRequest(@NotNull String refreshToken) {

    @Override
    public String toString() {
        return "RefreshRequest[***]";
    }
}
