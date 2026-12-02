package app.sheasy.notify;

import java.net.URI;
import java.time.Clock;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import tools.jackson.databind.ObjectMapper;

/**
 * FCM HTTP v1 when {@code FCM_CREDENTIALS} (the Firebase service account JSON key, as text) is set, else the stub.
 * RequiredConfigGuard requires {@code FCM_CREDENTIALS} in stg/prod, so the stub can run only in dev and test; an
 * invalid key fails startup. There is no separate {@code PUSH_PROVIDER}.
 */
@Configuration
class PushSenderConfig {

    @Bean
    PushSender pushSender(@Value("${sheasy.push.fcm-credentials:}") String credentials,
                          @Value("${sheasy.push.token-url:https://oauth2.googleapis.com/token}") URI tokenUrl,
                          @Value("${sheasy.push.fcm-url:https://fcm.googleapis.com}") URI fcmUrl,
                          ObjectMapper mapper, Clock clock) {
        return credentials.isBlank() ? new StubPushSender() : new FcmPushSender(credentials, tokenUrl, fcmUrl, mapper, clock);
    }
}
