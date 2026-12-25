package app.sheasy.config;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;

/** Unit test of the guard without a database (the full startup is in {@link DeployedProfileStartupTest}). */
class RequiredConfigGuardTest {

    private final RequiredConfigGuard guard = new RequiredConfigGuard();

    private static MockEnvironment prod() {
        MockEnvironment env = new MockEnvironment();
        env.setActiveProfiles("prod");
        RequiredConfigGuard.REQUIRED_IN_DEPLOYED.forEach(name -> env.setProperty(name, "x"));
        env.setProperty("EMAIL_PROVIDER", "acme");
        env.setProperty(RequiredConfigGuard.EMAIL_PROVIDER_API_KEY, "k");
        env.setProperty("WEB_INTERNAL_KEY", "0123456789abcdef0123456789abcdef");
        return env;
    }

    @Test
    void googleAndAppleVariablesAreNotRequiredUntilAuth02() {
        assertThat(RequiredConfigGuard.REQUIRED_IN_DEPLOYED)
                .noneMatch(name -> name.equals("GOOGLE_CLIENT_IDS") || name.startsWith("APPLE_"));
        assertThatCode(() -> guard.postProcessEnvironment(prod(), null)).doesNotThrowAnyException();
    }

    @Test
    void stubEmailProviderIsStillForbiddenInProd() {
        MockEnvironment env = prod();
        env.setProperty("EMAIL_PROVIDER", "stub");
        assertThatThrownBy(() -> guard.postProcessEnvironment(env, null))
                .hasMessageContaining("EMAIL_PROVIDER=stub is not allowed in profile 'prod'");
    }

    @Test
    void otherRequiredVariableIsStillRequired() {
        MockEnvironment env = prod();
        env.setProperty("HMAC_SECRET", " ");
        assertThatThrownBy(() -> guard.postProcessEnvironment(env, null))
                .hasMessageContaining("Missing required configuration").hasMessageContaining("HMAC_SECRET");
    }

    /** SUP-T0 S-SEC-5: no support actor list in stg/prod → startup fails naming SUPPORT_ACTORS. */
    @org.junit.jupiter.params.ParameterizedTest
    @org.junit.jupiter.params.provider.CsvSource(delimiter = '|', value = {"prod|''", "stg|''", "prod|' , '", "stg|,",
            "prod|' ,, '"})
    void supportActorsAreRequiredInDeployedProfiles(String profile, String actors) {
        MockEnvironment env = prod();
        env.setActiveProfiles(profile);
        env.setProperty("SUPPORT_ACTORS", actors);
        assertThatThrownBy(() -> guard.postProcessEnvironment(env, null))
                .hasMessageContaining("Missing required configuration").hasMessageContaining("SUPPORT_ACTORS");
    }

    @Test
    void invalidSupportActorNameFailsStartup() {
        assertThatThrownBy(() -> new app.sheasy.supporttools.SupportProperties(true, 8081, java.util.List.of("tural", "Rufat")))
                .hasMessageContaining("SUPPORT_ACTORS");
    }
}
