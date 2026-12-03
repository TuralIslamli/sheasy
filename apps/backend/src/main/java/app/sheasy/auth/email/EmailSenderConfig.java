package app.sheasy.auth.email;

import app.sheasy.auth.AuthProperties;
import java.net.URI;
import java.util.ArrayList;
import java.util.List;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;
import tools.jackson.databind.ObjectMapper;

/**
 * Selects the {@link EmailSender} by exact match of {@code EMAIL_PROVIDER} (Leyla PROFILE-06 F-3, docs/SECURITY.md):
 * {@code stub}, or the HTTP adapter when {@code EMAIL_PROVIDER} equals {@code EMAIL_HTTP_PROVIDER_NAME}. Any other value
 * fails startup, so a typo never reaches the first sign-in. {@code stub} in prod is refused earlier by RequiredConfigGuard.
 * Errors name variables and known providers, never secret values.
 */
@Configuration
public class EmailSenderConfig {

    static final String STUB = "stub";

    @Bean
    public EmailSender emailSender(AuthProperties properties, ObjectMapper objectMapper, Environment environment) {
        AuthProperties.Email email = properties.email();
        if (environment.acceptsProfiles(Profiles.of(MailpitEmailSender.PROFILE))) {
            // Local acceptance mailbox (D-72); RequiredConfigGuard allows this profile only together with dev.
            return new MailpitEmailSender(MailpitEmailSender.URL, objectMapper);
        }
        String provider = email.provider();
        if (STUB.equals(provider)) {
            return new StubEmailSender();
        }
        String httpName = email.http().providerName();
        if (!isBlank(httpName) && httpName.equals(provider)) {
            if (isBlank(email.http().url())) {
                throw new IllegalStateException("EMAIL_HTTP_URL is required for EMAIL_PROVIDER=" + httpName);
            }
            if (isBlank(email.apiKey())) {
                throw new IllegalStateException("EMAIL_PROVIDER_API_KEY is required for EMAIL_PROVIDER=" + httpName);
            }
            URI url = URI.create(email.http().url().trim());
            if (!"https".equals(url.getScheme()) && !"http".equals(url.getScheme())) {
                throw new IllegalStateException("EMAIL_HTTP_URL must be an http(s) URL");
            }
            // Security review AUTH-01 L-2: the API key goes in a header, so deployed profiles accept only https.
            if (!"https".equals(url.getScheme()) && environment.acceptsProfiles(Profiles.of("stg", "prod"))) {
                throw new IllegalStateException("EMAIL_HTTP_URL must be an https URL in profiles stg and prod");
            }
            return new HttpEmailSender(url, email.apiKey(), email.from(), objectMapper);
        }
        List<String> known = new ArrayList<>(List.of(STUB));
        if (!isBlank(httpName)) {
            known.add(httpName);
        }
        throw new IllegalStateException("EMAIL_PROVIDER has no adapter in this build; known providers: " + known);
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }
}
