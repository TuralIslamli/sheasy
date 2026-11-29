package app.sheasy.auth;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * Configuration of sign-in by email code (AUTH-01). Limits are not bound here: {@link AuthLimits} validates them and
 * names the environment variable on error.
 */
@Validated
@ConfigurationProperties(prefix = "sheasy")
public record AuthProperties(
        @NotBlank String otpPepper,
        @Valid @NotNull Email email,
        @Valid @NotNull Legal legal) {

    public record Email(
            @NotBlank String provider,
            String apiKey,
            @NotBlank String from,
            Http http) {

        public Http http() {
            return http == null ? new Http(null, null) : http;
        }
    }

    /** HTTP adapter: {@code providerName} is the {@code EMAIL_PROVIDER} value that selects it (R1-06, Qabil). */
    public record Http(String providerName, String url) {
    }

    public record Legal(@NotBlank String termsVersion, @NotBlank String privacyPolicyVersion) {
    }
}
