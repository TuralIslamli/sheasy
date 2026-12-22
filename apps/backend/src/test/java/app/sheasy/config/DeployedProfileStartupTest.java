package app.sheasy.config;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import app.sheasy.SheasyApplication;
import app.sheasy.support.TestFcmCredentials;
import app.sheasy.support.TestInfra;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.web.server.servlet.context.ServletWebServerApplicationContext;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.provisioning.InMemoryUserDetailsManager;

/**
 * AC: prod fails to start without TRUSTED_PROXY_HOPS or any secret (AUTH-00) or without the email / Google / Apple keys
 * (PROFILE-06); with full configuration it starts and sends HSTS.
 * Runs the real application with the {@code prod} / {@code stg} profile against the test PostgreSQL and Redis.
 */
@ExtendWith(OutputCaptureExtension.class)
class DeployedProfileStartupTest {

    static Iterable<String> requiredVariables() {
        return RequiredConfigGuard.REQUIRED_IN_DEPLOYED;
    }

    @ParameterizedTest
    @MethodSource("requiredVariables")
    void prodFailsToStartWithoutRequiredVariable(String variable) {
        assumeTrue(System.getenv(variable) == null, variable + " is set in the environment of this test run");
        Map<String, Object> config = fullConfig();
        config.remove(variable);

        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("Missing required configuration")
                .hasStackTraceContaining(variable);
    }

    /** Leyla PROFILE-02 F-3: an env value replaces the whole reserved list; an empty or incomplete list stops startup. */
    @ParameterizedTest
    @ValueSource(strings = {"", " ", "api,support,sheasy,birbank,kapitalbank,birpay"})
    void prodFailsToStartWithEmptyOrIncompleteReservedSlugs(String value) {
        Map<String, Object> config = fullConfig();
        config.put("SLUG_RESERVED", value);
        assertThatThrownBy(() -> start("prod", config).close()).hasStackTraceContaining("sheasy.slug.reserved must contain");
    }

    @Test
    void prodFailsToStartWithEmptyReservedSlugPrefixes() {
        Map<String, Object> config = fullConfig();
        config.put("SLUG_RESERVED_PREFIXES", "");
        assertThatThrownBy(() -> start("prod", config).close()).hasStackTraceContaining("sheasy.slug.reserved must contain");
    }

    /** PROFILE-06 rule 5: a real email provider needs its API key; the stub does not. */
    @Test
    void prodFailsToStartWithRealEmailProviderWithoutApiKey() {
        assumeTrue(System.getenv("EMAIL_PROVIDER_API_KEY") == null);
        Map<String, Object> config = fullConfig();
        config.remove("EMAIL_PROVIDER_API_KEY");
        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("Missing required configuration")
                .hasStackTraceContaining("EMAIL_PROVIDER_API_KEY");
    }

    /** D-66: the stub email provider never delivers codes, so prod must not start with it (even with an API key). */
    @Test
    void prodFailsToStartWithStubEmailProvider() {
        Map<String, Object> config = fullConfig();
        config.put("EMAIL_PROVIDER", "stub");
        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("EMAIL_PROVIDER=stub is not allowed in profile 'prod'");
    }

    /** Leyla PROFILE-06 F-3: the stub ban does not depend on letter case or spaces. */
    @ParameterizedTest
    @ValueSource(strings = {"STUB", "Stub", " stub", "stub "})
    void prodFailsToStartWithStubInAnyCaseOrPadding(String value) {
        Map<String, Object> config = fullConfig();
        config.put("EMAIL_PROVIDER", value);
        assertThatThrownBy(() -> start("prod", config).close()).hasStackTraceContaining("EMAIL_PROVIDER");
    }

    /** Leyla PROFILE-06 F-3: the provider is selected by exact match, so a value that is not a lower-case name fails. */
    @ParameterizedTest
    @ValueSource(strings = {"Postmark", "post mark", "postmark;", "STUB"})
    void stgFailsToStartWithMalformedEmailProvider(String value) {
        Map<String, Object> config = fullConfig();
        config.put("EMAIL_PROVIDER", value);
        assertThatThrownBy(() -> start("stg", config).close())
                .hasStackTraceContaining("EMAIL_PROVIDER must be a lower-case provider name");
    }

    /** Leyla PROFILE-06 F-3 / AUTH-01: an EMAIL_PROVIDER without an adapter (e.g. a typo) fails startup. */
    @ParameterizedTest
    @ValueSource(strings = {"prod", "stg"})
    void unknownEmailProviderFailsStartup(String profile) {
        Map<String, Object> config = fullConfig();
        config.put("EMAIL_PROVIDER", "postmrak");
        assertThatThrownBy(() -> start(profile, config).close())
                .hasStackTraceContaining("EMAIL_PROVIDER has no adapter in this build");
    }

    @Test
    void prodWithoutConfiguredHttpAdapterFailsStartup() {
        Map<String, Object> config = fullConfig();
        config.remove("EMAIL_HTTP_PROVIDER_NAME");
        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("EMAIL_PROVIDER has no adapter in this build");
    }

    @Test
    void httpAdapterWithoutUrlFailsStartup() {
        Map<String, Object> config = fullConfig();
        config.remove("EMAIL_HTTP_URL");
        assertThatThrownBy(() -> start("prod", config).close()).hasStackTraceContaining("EMAIL_HTTP_URL is required");
    }

    /** Security review AUTH-01 L-2: the provider API key never goes over plain http in deployed profiles. */
    @ParameterizedTest
    @ValueSource(strings = {"stg", "prod"})
    void httpAdapterWithPlainHttpUrlFailsStartup(String profile) {
        Map<String, Object> config = fullConfig();
        config.put("EMAIL_HTTP_URL", "http://email-provider.invalid/send");
        assertThatThrownBy(() -> start(profile, config).close())
                .hasStackTraceContaining("EMAIL_HTTP_URL must be an https URL in profiles stg and prod");
    }

    @Test
    void stgStartsWithStubEmailProviderWithoutApiKey() {
        Map<String, Object> config = fullConfig();
        config.put("EMAIL_PROVIDER", "stub");
        config.remove("EMAIL_PROVIDER_API_KEY");
        start("stg", config).close();
    }

    @Test
    void smsIsNoLongerRequired() {
        // D-56: SMS sign-in removed. fullConfig() has no SMS_* key and prod starts (prodStartsWithFullConfigurationAndSendsHsts).
        assertThat(RequiredConfigGuard.REQUIRED_IN_DEPLOYED).noneMatch(name -> name.startsWith("SMS_"))
                .contains("EMAIL_PROVIDER");
        assertThat(fullConfig()).doesNotContainKey("SMS_PROVIDER");
    }

    /** Qabil: Google/Apple sign-in (AUTH-02) is not in the code and there is no Apple account (D-109). */
    @Test
    void prodStartsWithoutGoogleAndAppleVariablesUntilAuth02() {
        Map<String, Object> config = fullConfig();
        config.keySet().removeIf(name -> name.equals("GOOGLE_CLIENT_IDS") || name.startsWith("APPLE_"));
        assumeTrue(System.getenv("GOOGLE_CLIENT_IDS") == null);
        start("prod", config).close();
    }

    /** Leyla BOOKING-01 F-3: release-1 §6.13 rule 11 needs ≥ 32 random bytes; the value is never printed. */
    @ParameterizedTest
    @ValueSource(strings = {"stg", "prod"})
    void shortWebInternalKeyFailsStartup(String profile) {
        Map<String, Object> config = fullConfig();
        String shortKey = "short-internal-key-31-bytes-xyz";
        config.put("WEB_INTERNAL_KEY", shortKey);
        assertThatThrownBy(() -> start(profile, config).close())
                .hasStackTraceContaining("WEB_INTERNAL_KEY must have at least 32 bytes")
                .satisfies(error -> assertThat(stackTrace(error)).doesNotContain(shortKey));
    }

    /** BOOKING-02: the Turnstile secret is needed only to switch the captcha on (keys are created by Tural, D-39). */
    @Test
    void prodStartsWithoutTurnstileSecretWhileCaptchaIsOff() {
        assumeTrue(System.getenv("TURNSTILE_SECRET_KEY") == null);
        Map<String, Object> config = fullConfig();
        config.remove("TURNSTILE_SECRET_KEY");
        start("prod", config).close();
    }

    @Test
    void prodFailsToStartWithCaptchaOnAndNoTurnstileSecret() {
        assumeTrue(System.getenv("TURNSTILE_SECRET_KEY") == null);
        Map<String, Object> config = fullConfig();
        config.remove("TURNSTILE_SECRET_KEY");
        config.put("BOOKING_CAPTCHA_ENABLED", "true");
        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("TURNSTILE_SECRET_KEY is required when BOOKING_CAPTCHA_ENABLED=true");
    }

    @Test
    void stgFailsToStartWithoutTrustedProxyHops() {
        assumeTrue(System.getenv("TRUSTED_PROXY_HOPS") == null);
        Map<String, Object> config = fullConfig();
        config.remove("TRUSTED_PROXY_HOPS");
        assertThatThrownBy(() -> start("stg", config).close()).hasStackTraceContaining("TRUSTED_PROXY_HOPS");
    }

    @Test
    void errorDoesNotPrintSecretValues() {
        assumeTrue(System.getenv("HMAC_SECRET") == null);
        Map<String, Object> config = fullConfig();
        config.remove("HMAC_SECRET");
        assertThatThrownBy(() -> start("prod", config).close())
                .satisfies(error -> assertThat(stackTrace(error))
                        .doesNotContain((String) config.get("OTP_PEPPER"))
                        .doesNotContain((String) config.get("DB_PASSWORD"))
                        .doesNotContain((String) config.get("APPLE_PRIVATE_KEY"))
                        .doesNotContain((String) config.get("APPLE_TOKEN_ENC_KEY")));
    }

    /** NOTIFY-02: FCM credentials come only from FCM_CREDENTIALS; a value that is not a service account key stops startup. */
    @ParameterizedTest
    @ValueSource(strings = {"{}", "not-json-fcm-marker", "{\"project_id\":\"sheasy-test\",\"client_email\":\"a@b.c\",\"private_key\":\"fcm-marker\"}"})
    void invalidFcmCredentialsFailStartupWithoutPrintingThem(String value) {
        Map<String, Object> config = fullConfig();
        config.put("FCM_CREDENTIALS", value);
        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("FCM_CREDENTIALS must be a Firebase service account JSON key")
                .satisfies(error -> assertThat(stackTrace(error)).doesNotContain("fcm-marker"));
    }

    /** Leyla NOTIFY-02 F-3: the push endpoints cannot be pointed away from Google in a deployed profile. */
    @Test
    void prodRefusesANonGooglePushTokenUrl() {
        Map<String, Object> config = fullConfig();
        config.put("sheasy.push.token-url", "https://push-token.invalid/token");
        assertThatThrownBy(() -> start("prod", config).close())
                .hasStackTraceContaining("sheasy.push.token-url must be https://oauth2.googleapis.com");
    }

    /** D-72: the local mailbox profile cannot be switched on outside dev, even with full configuration. */
    @ParameterizedTest
    @ValueSource(strings = {"prod", "stg", "test"})
    void mailpitProfileFailsStartupOutsideDev(String profile) {
        assertThatThrownBy(() -> new SpringApplicationBuilder(SheasyApplication.class)
                .profiles(profile, "mailpit").properties(fullConfig()).run().close())
                .hasStackTraceContaining("Profile 'mailpit' is allowed only together with 'dev'");
    }

    @Test
    void startingWithoutProfileFails() {
        assertThatThrownBy(() -> new SpringApplicationBuilder(SheasyApplication.class).properties(fullConfig()).run().close())
                .hasStackTraceContaining("must be active");
    }

    @Test
    void prodStartsWithFullConfigurationAndSendsHsts() throws Exception {
        try (ConfigurableApplicationContext context = start("prod", fullConfig())) {
            int port = ((ServletWebServerApplicationContext) context).getWebServer().getPort();
            HttpResponse<String> response = HttpClient.newHttpClient().send(
                    HttpRequest.newBuilder(URI.create("http://localhost:" + port + "/actuator/health")).build(),
                    HttpResponse.BodyHandlers.ofString());

            assertThat(response.statusCode()).isEqualTo(200);
            assertThat(response.headers().firstValue("Strict-Transport-Security").orElse(""))
                    .matches("max-age=31536000\\s*;\\s*includeSubDomains");
            assertThat(response.headers().firstValue("X-Content-Type-Options")).hasValue("nosniff");

            HttpResponse<String> docs = HttpClient.newHttpClient().send(
                    HttpRequest.newBuilder(URI.create("http://localhost:" + port + "/v3/api-docs")).build(),
                    HttpResponse.BodyHandlers.ofString());
            assertThat(docs.statusCode()).as("springdoc is off in prod").isEqualTo(404);
        }
    }

    /** QA D-1: no Spring Boot default user and no generated password in logs. */
    @Test
    void prodStartupLogsNoGeneratedPasswordAndHasNoInMemoryUsers(CapturedOutput output) {
        try (ConfigurableApplicationContext context = start("prod", fullConfig())) {
            assertThat(output.getAll()).doesNotContain("generated security password");
            assertThat(context.getBeanNamesForType(InMemoryUserDetailsManager.class)).isEmpty();
            assertThat(context.getBeanNamesForType(UserDetailsService.class)).isEmpty();
        }
    }

    private static ConfigurableApplicationContext start(String profile, Map<String, Object> config) {
        return new SpringApplicationBuilder(SheasyApplication.class).profiles(profile).properties(config).run();
    }

    private static Map<String, Object> fullConfig() {
        KeyPair pair = rsaKeyPair();
        Base64.Encoder b64 = Base64.getMimeEncoder(64, "\n".getBytes());
        Map<String, Object> config = new HashMap<>();
        config.put("server.port", "0");
        config.put("DB_URL", TestInfra.dbUrl());
        config.put("DB_USER", TestInfra.dbUser());
        config.put("DB_PASSWORD", TestInfra.dbPassword());
        config.put("REDIS_URL", TestInfra.redisUrl());
        config.put("JWT_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\n" + b64.encodeToString(pair.getPrivate().getEncoded())
                + "\n-----END PRIVATE KEY-----");
        config.put("JWT_PUBLIC_KEY", "-----BEGIN PUBLIC KEY-----\n" + b64.encodeToString(pair.getPublic().getEncoded())
                + "\n-----END PUBLIC KEY-----");
        config.put("JWT_KID", "prod-test-1");
        config.put("HMAC_SECRET", "startup-test-hmac-secret-0123456789abcdef");
        config.put("OTP_PEPPER", "startup-test-otp-pepper-value");
        config.put("WEB_INTERNAL_KEY", "startup-test-web-internal-key-32-bytes-long");
        config.put("TURNSTILE_SECRET_KEY", "startup-test-turnstile");
        config.put("FCM_CREDENTIALS", TestFcmCredentials.json(pair.getPrivate()));
        config.put("TRUSTED_PROXY_HOPS", "1");
        config.put("EMAIL_PROVIDER", "postmark");
        config.put("EMAIL_PROVIDER_API_KEY", "startup-test-email-api-key");
        // AUTH-01: the HTTP adapter is selected by exact name; the URL is never called during startup.
        config.put("EMAIL_HTTP_PROVIDER_NAME", "postmark");
        config.put("EMAIL_HTTP_URL", "https://email-provider.invalid/send");
        config.put("SUPPORT_EMAIL", "support@sheasy.az");
        config.put("SUPPORT_ACTORS", "tural");
        config.put("SUPPORT_PORT", "0");
        config.put("GOOGLE_CLIENT_IDS", "ios-client.apps.googleusercontent.com,server-client.apps.googleusercontent.com");
        config.put("APPLE_BUNDLE_ID", "az.sheasy.app");
        config.put("APPLE_TEAM_ID", "TEAM123456");
        config.put("APPLE_KEY_ID", "KEY1234567");
        config.put("APPLE_PRIVATE_KEY", "startup-test-apple-private-key");
        config.put("APPLE_TOKEN_ENC_KEY", "startup-test-apple-token-enc-key-0123456789");
        config.put("TERMS_VERSION", "2026-12-01");
        config.put("PRIVACY_POLICY_VERSION", "2026-12-01");
        return config;
    }

    private static KeyPair rsaKeyPair() {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
            generator.initialize(2048);
            return generator.generateKeyPair();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    private static String stackTrace(Throwable error) {
        java.io.StringWriter writer = new java.io.StringWriter();
        error.printStackTrace(new java.io.PrintWriter(writer));
        return writer.toString();
    }
}
