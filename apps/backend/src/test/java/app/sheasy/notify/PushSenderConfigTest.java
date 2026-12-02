package app.sheasy.notify;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.support.TestFcmCredentials;
import java.net.URI;
import java.time.Clock;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.mock.env.MockEnvironment;
import tools.jackson.databind.json.JsonMapper;

/** Leyla NOTIFY-02 F-3: in stg/prod no stub (checked on the bound property) and only Google's https endpoints. */
class PushSenderConfigTest {

    private static final URI TOKEN = URI.create("https://oauth2.googleapis.com/token");
    private static final URI FCM = URI.create("https://fcm.googleapis.com");

    private static PushSender sender(String profile, String credentials, URI token, URI fcm) {
        MockEnvironment environment = new MockEnvironment();
        environment.setActiveProfiles(profile);
        return new PushSenderConfig().pushSender(credentials, token, fcm, JsonMapper.builder().build(), Clock.systemUTC(), environment);
    }

    @ParameterizedTest
    @ValueSource(strings = {"dev", "test"})
    void localProfilesUseTheStubWithoutCredentialsAndAcceptAnyUrl(String profile) {
        assertThat(sender(profile, "", TOKEN, FCM)).isInstanceOf(StubPushSender.class);
        assertThat(sender(profile, TestFcmCredentials.json(), URI.create("http://127.0.0.1:1/token"), URI.create("http://127.0.0.1:1")))
                .isInstanceOf(FcmPushSender.class);
    }

    @ParameterizedTest
    @ValueSource(strings = {"stg", "prod"})
    void deployedProfilesRefuseBlankCredentialsProperty(String profile) {
        assertThatThrownBy(() -> sender(profile, " ", TOKEN, FCM)).hasMessageContaining("FCM_CREDENTIALS is required");
        assertThat(sender(profile, TestFcmCredentials.json(), TOKEN, FCM)).isInstanceOf(FcmPushSender.class);
    }

    @ParameterizedTest
    @ValueSource(strings = {"http://oauth2.googleapis.com/token", "https://oauth2.googleapis.com.evil.example/token",
            "https://evil.example/token", "https://oauth2.googleapis.com:8443/token", "https://user@oauth2.googleapis.com/token"})
    void deployedProfilesRefuseOtherTokenUrls(String url) {
        assertThatThrownBy(() -> sender("prod", TestFcmCredentials.json(), URI.create(url), FCM))
                .hasMessage("sheasy.push.token-url must be https://oauth2.googleapis.com in profiles stg and prod");
    }

    @ParameterizedTest
    @ValueSource(strings = {"http://fcm.googleapis.com", "https://127.0.0.1", "https://fcm.googleapis.com.evil.example"})
    void deployedProfilesRefuseOtherFcmUrls(String url) {
        assertThatThrownBy(() -> sender("stg", TestFcmCredentials.json(), TOKEN, URI.create(url)))
                .hasMessage("sheasy.push.fcm-url must be https://fcm.googleapis.com in profiles stg and prod");
    }
}
