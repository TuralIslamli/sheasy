package app.sheasy.profile.api;

import app.sheasy.auth.AppLocale;
import jakarta.validation.constraints.NotNull;

/** {@code LocaleRequest}. */
public record LocaleRequest(@NotNull AppLocale locale) {
}
