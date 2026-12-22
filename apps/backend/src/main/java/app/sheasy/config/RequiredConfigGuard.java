package app.sheasy.config;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.boot.EnvironmentPostProcessor;
import org.springframework.boot.SpringApplication;
import org.springframework.core.Ordered;
import org.springframework.core.env.ConfigurableEnvironment;

/**
 * Fails startup before any bean is created when configuration is unsafe (AUTH-00 rules 8 and 12):
 * <ul>
 *   <li>exactly one of the known profiles {@code dev, test, stg, prod} must be active;</li>
 *   <li>in {@code stg}/{@code prod} every variable in {@link #REQUIRED_IN_DEPLOYED} must be set and non-blank
 *       (there are no defaults for them in any application*.yml that these profiles load); {@code GOOGLE_CLIENT_IDS} and
 *       {@code APPLE_*} are optional until Google/Apple sign-in exists (AUTH-02);</li>
 *   <li>in {@code stg}/{@code prod} {@code EMAIL_PROVIDER_API_KEY} is required unless {@code EMAIL_PROVIDER=stub}
 *       (PROFILE-06 rule 5);</li>
 *   <li>{@code EMAIL_PROVIDER}, when set, is a lower-case provider name ({@code [a-z][a-z0-9-]*}, no spaces), so the provider
 *       is always selected by exact match (Leyla PROFILE-06 F-3);</li>
 *   <li>in {@code stg}/{@code prod} {@code WEB_INTERNAL_KEY} has at least 32 bytes (release-1 §6.13 rule 11, Leyla
 *       BOOKING-01 F-3);</li>
 *   <li>in {@code prod} {@code EMAIL_PROVIDER=stub} is forbidden in any letter case: sign-in codes would never be
 *       delivered (D-66);</li>
 *   <li>the local mailbox profile {@code mailpit} is allowed only together with {@code dev} (local acceptance, D-72).</li>
 * </ul>
 * The error lists variable names only, never values.
 */
public class RequiredConfigGuard implements EnvironmentPostProcessor, Ordered {

    static final Set<String> KNOWN_PROFILES = Set.of("dev", "test", "stg", "prod");
    static final Set<String> DEPLOYED_PROFILES = Set.of("stg", "prod");
    static final String MAILPIT_PROFILE = "mailpit";

    static final List<String> REQUIRED_IN_DEPLOYED = List.of(
            "DB_URL", "DB_USER", "DB_PASSWORD", "REDIS_URL",
            "JWT_PRIVATE_KEY", "JWT_PUBLIC_KEY", "JWT_KID",
            "HMAC_SECRET", "OTP_PEPPER", "WEB_INTERNAL_KEY", "FCM_CREDENTIALS",
            "TRUSTED_PROXY_HOPS",
            "EMAIL_PROVIDER", "SUPPORT_EMAIL", "SUPPORT_ACTORS",
            "TERMS_VERSION", "PRIVACY_POLICY_VERSION");
    // shortcut: GOOGLE_CLIENT_IDS and APPLE_* are not required while no code reads them (Google/Apple sign-in is AUTH-02,
    // no Apple account, D-109); AUTH-02 makes them required again for the provider it switches on.

    static final String EMAIL_PROVIDER_API_KEY = "EMAIL_PROVIDER_API_KEY";
    static final String STUB_EMAIL_PROVIDER = "stub";
    static final int WEB_INTERNAL_KEY_MIN_BYTES = 32;
    static final Pattern EMAIL_PROVIDER_FORMAT = Pattern.compile("^[a-z][a-z0-9-]*$");

    @Override
    public void postProcessEnvironment(ConfigurableEnvironment environment, SpringApplication application) {
        List<String> active = Arrays.stream(environment.getActiveProfiles()).filter(KNOWN_PROFILES::contains).toList();
        if (active.size() != 1) {
            throw new IllegalStateException(
                    "Exactly one of the profiles " + KNOWN_PROFILES + " must be active, got " + active);
        }
        if (Arrays.asList(environment.getActiveProfiles()).contains(MAILPIT_PROFILE) && !"dev".equals(active.get(0))) {
            throw new IllegalStateException("Profile 'mailpit' is allowed only together with 'dev'");
        }
        if (!DEPLOYED_PROFILES.contains(active.get(0))) {
            return;
        }
        List<String> missing = new ArrayList<>(REQUIRED_IN_DEPLOYED.stream()
                .filter(name -> isBlank(environment.getProperty(name))
                        // A list of only separators (" , ") binds to an empty actor list: as missing (Idrak SUP-T0).
                        || "SUPPORT_ACTORS".equals(name) && environment.getProperty(name).replace(",", "").isBlank())
                .toList());
        String emailProvider = environment.getProperty("EMAIL_PROVIDER");
        if (!isBlank(emailProvider) && !EMAIL_PROVIDER_FORMAT.matcher(emailProvider).matches()) {
            // The value itself is not printed (it is not secret, but the guard never prints values).
            throw new IllegalStateException("EMAIL_PROVIDER must be a lower-case provider name without spaces");
        }
        if (!isBlank(emailProvider) && !STUB_EMAIL_PROVIDER.equals(emailProvider.trim())
                && isBlank(environment.getProperty(EMAIL_PROVIDER_API_KEY))) {
            missing.add(EMAIL_PROVIDER_API_KEY);
        }
        if ("prod".equals(active.get(0)) && !isBlank(emailProvider) && STUB_EMAIL_PROVIDER.equalsIgnoreCase(emailProvider.trim())) {
            throw new IllegalStateException("EMAIL_PROVIDER=stub is not allowed in profile 'prod'");
        }
        String internalKey = environment.getProperty("WEB_INTERNAL_KEY");
        if (!isBlank(internalKey) && internalKey.getBytes(StandardCharsets.UTF_8).length < WEB_INTERNAL_KEY_MIN_BYTES) {
            throw new IllegalStateException("WEB_INTERNAL_KEY must have at least " + WEB_INTERNAL_KEY_MIN_BYTES + " bytes");
        }
        if (!missing.isEmpty()) {
            throw new IllegalStateException(
                    "Missing required configuration for profile '" + active.get(0) + "': " + String.join(", ", missing));
        }
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    @Override
    public int getOrder() {
        // After ConfigDataEnvironmentPostProcessor, so profiles from config are known.
        return Ordered.LOWEST_PRECEDENCE;
    }
}
