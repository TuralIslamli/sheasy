package app.sheasy.config;

import java.util.Arrays;
import java.util.List;
import java.util.Set;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.env.EnvironmentPostProcessor;
import org.springframework.core.Ordered;
import org.springframework.core.env.ConfigurableEnvironment;

/**
 * Fails startup before any bean is created when configuration is unsafe (AUTH-00 rules 8 and 12):
 * <ul>
 *   <li>exactly one of the known profiles {@code dev, test, stg, prod} must be active;</li>
 *   <li>in {@code stg}/{@code prod} every variable in {@link #REQUIRED_IN_DEPLOYED} must be set and non-blank
 *       (there are no defaults for them in any application*.yml that these profiles load).</li>
 * </ul>
 * The error lists variable names only, never values.
 */
public class RequiredConfigGuard implements EnvironmentPostProcessor, Ordered {

    static final Set<String> KNOWN_PROFILES = Set.of("dev", "test", "stg", "prod");
    static final Set<String> DEPLOYED_PROFILES = Set.of("stg", "prod");

    static final List<String> REQUIRED_IN_DEPLOYED = List.of(
            "DB_URL", "DB_USER", "DB_PASSWORD", "REDIS_URL",
            "JWT_PRIVATE_KEY", "JWT_PUBLIC_KEY", "JWT_KID",
            "HMAC_SECRET", "OTP_PEPPER", "WEB_INTERNAL_KEY", "TURNSTILE_SECRET_KEY", "FCM_CREDENTIALS",
            "TRUSTED_PROXY_HOPS",
            "SMS_PROVIDER", "TERMS_VERSION", "PRIVACY_POLICY_VERSION");

    @Override
    public void postProcessEnvironment(ConfigurableEnvironment environment, SpringApplication application) {
        List<String> active = Arrays.stream(environment.getActiveProfiles()).filter(KNOWN_PROFILES::contains).toList();
        if (active.size() != 1) {
            throw new IllegalStateException(
                    "Exactly one of the profiles " + KNOWN_PROFILES + " must be active, got " + active);
        }
        if (!DEPLOYED_PROFILES.contains(active.get(0))) {
            return;
        }
        List<String> missing = REQUIRED_IN_DEPLOYED.stream()
                .filter(name -> isBlank(environment.getProperty(name)))
                .toList();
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
