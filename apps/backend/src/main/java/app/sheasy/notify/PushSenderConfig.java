package app.sheasy.notify;

import java.net.URI;
import java.time.Clock;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;
import tools.jackson.databind.ObjectMapper;

/**
 * FCM HTTP v1 when {@code FCM_CREDENTIALS} (the Firebase service account JSON key, as text) is set, else the stub
 * (dev, test). In stg/prod (Leyla NOTIFY-02 F-3) the bound property itself must be non-blank, so no override can bring
 * the stub back, and both URLs must be https on Google's hosts. An invalid key fails startup. No {@code PUSH_PROVIDER}.
 */
@Configuration
class PushSenderConfig {

    static final String TOKEN_HOST = "oauth2.googleapis.com";
    static final String FCM_HOST = "fcm.googleapis.com";

    @Bean
    PushSender pushSender(@Value("${sheasy.push.fcm-credentials:}") String credentials,
                          @Value("${sheasy.push.token-url:https://" + TOKEN_HOST + "/token}") URI tokenUrl,
                          @Value("${sheasy.push.fcm-url:https://" + FCM_HOST + "}") URI fcmUrl,
                          ObjectMapper mapper, Clock clock, Environment environment) {
        if (environment.acceptsProfiles(Profiles.of("stg", "prod"))) {
            if (credentials.isBlank()) {
                throw new IllegalStateException("FCM_CREDENTIALS is required in profiles stg and prod");
            }
            requireGoogle(tokenUrl, TOKEN_HOST, "sheasy.push.token-url");
            requireGoogle(fcmUrl, FCM_HOST, "sheasy.push.fcm-url");
        }
        return credentials.isBlank() ? new StubPushSender() : new FcmPushSender(credentials, tokenUrl, fcmUrl, mapper, clock);
    }

    private static void requireGoogle(URI url, String host, String property) {
        if (!"https".equals(url.getScheme()) || !host.equals(url.getHost()) || url.getPort() != -1 || url.getUserInfo() != null) {
            throw new IllegalStateException(property + " must be https://" + host + " in profiles stg and prod");
        }
    }
}
