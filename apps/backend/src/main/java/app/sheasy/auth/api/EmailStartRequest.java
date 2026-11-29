package app.sheasy.auth.api;

import app.sheasy.auth.AppLocale;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.Locale;

/** {@code EmailStartRequest}. The email is trimmed and lower-cased before validation (AUTH-01 rule 1). */
public record EmailStartRequest(
        @NotNull @Size(max = 254) @NormalizedEmail String email,
        @NotNull AppLocale locale) {

    public EmailStartRequest {
        email = email == null ? null : email.trim().toLowerCase(Locale.ROOT);
    }

    @Override
    public String toString() {
        return "EmailStartRequest[locale=" + locale + "]";
    }
}
