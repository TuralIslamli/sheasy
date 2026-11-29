package app.sheasy.config;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Duration;
import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * Application configuration used by the foundation. Values come from environment variables
 * (see application.yml); other env vars of AUTH-00 are mapped in application.yml and bound
 * by the tasks that use them.
 */
@Validated
@ConfigurationProperties(prefix = "sheasy")
public record SheasyProperties(
        @NotBlank @Size(min = 32) String hmacSecret,
        @Valid @NotNull Jwt jwt,
        @Valid @NotNull TrustedProxy trustedProxy,
        @Valid @NotNull Cors cors,
        boolean hstsEnabled) {

    public record Jwt(
            String privateKey,
            String publicKey,
            @NotBlank String kid,
            @NotNull Duration accessTokenTtl,
            boolean generateEphemeralKeys) {
    }

    public record TrustedProxy(
            @NotNull @Min(0) Integer hops,
            boolean cloudflare,
            List<String> cloudflareIpRanges) {

        public List<String> cloudflareIpRanges() {
            return cloudflareIpRanges == null ? List.of() : cloudflareIpRanges;
        }
    }

    public record Cors(List<String> allowedOrigins) {

        public List<String> allowedOrigins() {
            return allowedOrigins == null ? List.of() : allowedOrigins;
        }
    }
}
