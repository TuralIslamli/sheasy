package app.sheasy.auth.api;

import app.sheasy.auth.AppLocale;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;

/** {@code EmailVerifyRequest} ({@code LegalAcceptance} + challenge, code, locale). */
public record EmailVerifyRequest(
        @NotNull UUID challengeId,
        @NotNull @Pattern(regexp = "^[0-9]{6}$") String code,
        @NotNull AppLocale locale,
        @NotNull @Pattern(regexp = "^\\d{4}-\\d{2}-\\d{2}$") String acceptedTermsVersion,
        @NotNull @Pattern(regexp = "^\\d{4}-\\d{2}-\\d{2}$") String acceptedPrivacyPolicyVersion) {

    @Override
    public String toString() {
        return "EmailVerifyRequest[" + challengeId + "]";
    }
}
