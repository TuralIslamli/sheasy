package app.sheasy.profile.api;

import app.sheasy.auth.AppLocale;

/** {@code UpdateMeRequest}: at least one property (here: {@code locale}); an empty body is {@code 400 VALIDATION_ERROR}. */
public record UpdateMeRequest(AppLocale locale) {

    /** @return the locale; {@code 400 VALIDATION_ERROR field=locale} when it is absent or {@code null} */
    AppLocale requireLocale() {
        if (locale == null) {
            RequestErrors.Fields fields = new RequestErrors.Fields();
            fields.add("locale", "required");
            throw fields.toException();
        }
        return locale;
    }
}
