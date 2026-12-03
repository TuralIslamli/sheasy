package app.sheasy.profile.api;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;

/** {@code DeleteAccountByCodeRequest}; built by {@link DeleteAccountRequests}. The code is never logged. */
public record DeleteAccountByCodeRequest(
        @NotNull UUID challengeId,
        @NotNull @Pattern(regexp = "^[0-9]{6}$") String code) {

    @Override
    public String toString() {
        return "DeleteAccountByCodeRequest[" + challengeId + "]";
    }
}
