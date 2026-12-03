package app.sheasy.profile.api;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** {@code DeleteAccountByAppleRequest}; built by {@link DeleteAccountRequests}. No value is ever logged. */
public record DeleteAccountByAppleRequest(
        @NotNull @Size(max = 4096) String appleIdentityToken,
        @NotNull @Size(max = 1024) String authorizationCode,
        @NotNull @Size(min = 32, max = 128) String rawNonce) {

    @Override
    public String toString() {
        return "DeleteAccountByAppleRequest[***]";
    }
}
