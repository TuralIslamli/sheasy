package app.sheasy.profile.api;

import app.sheasy.auth.AppLocale;
import app.sheasy.auth.api.NormalizedEmail;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.Locale;

/** {@code EmailChangeRequest}. The address is trimmed and lower-cased before validation (AUTH-01 rule 1). */
public record EmailChangeRequest(
        @NotNull @Size(max = 254) @NormalizedEmail String newEmail,
        @NotNull AppLocale locale) {

    public EmailChangeRequest {
        newEmail = newEmail == null ? null : newEmail.trim().toLowerCase(Locale.ROOT);
    }

    @Override
    public String toString() {
        return "EmailChangeRequest[locale=" + locale + "]";
    }
}
