package app.sheasy.common.logging;

import ch.qos.logback.classic.spi.ILoggingEvent;
import java.util.Set;
import net.logstash.logback.composite.JsonWritingUtils;
import net.logstash.logback.composite.loggingevent.MessageJsonProvider;
import net.logstash.logback.marker.SingleFieldAppendingMarker;
import org.slf4j.helpers.MessageFormatter;
import tools.jackson.core.JsonGenerator;

/**
 * {@code message} field where structured arguments with sensitive names, e.g. {@code kv("clientName", name)} passed to a
 * {@code {}} placeholder, are rendered as {@code clientName=***}. Without this the value would be masked only in its JSON
 * field (logback path masks) but leak through the formatted message (Leyla AUTH-00 review п.4b).
 * Keep {@link #SENSITIVE_FIELDS} in sync with the {@code paths} of logback-spring.xml (checked by LogbackConfigurationTest).
 */
public class MaskingMessageJsonProvider extends MessageJsonProvider {

    static final Set<String> SENSITIVE_FIELDS = Set.of(
            "password", "newPassword", "code", "otp", "accessToken", "refreshToken", "verificationToken", "fcmToken",
            "captchaToken", "idToken", "identityToken", "authorizationCode", "rawNonce", "appleRefreshToken",
            "appleRefreshTokenEnc", "apple_refresh_token_enc", "notes", "label", "name", "clientName", "clientPhone", "phone",
            "phoneNumber", "contactPhone", "address", "displayName", "email", "newEmail", "query", "authorization", "Authorization", "X-Internal-Key",
            "X-Device-Id", "deviceId", "Idempotency-Key", "X-Forwarded-For", "CF-Connecting-IP", "ip");

    private static final String MASK = "***";

    @Override
    public void writeTo(JsonGenerator generator, ILoggingEvent event) {
        Object[] arguments = event.getArgumentArray();
        if (!hasSensitive(arguments)) {
            super.writeTo(generator, event);
            return;
        }
        Object[] masked = new Object[arguments.length];
        for (int i = 0; i < arguments.length; i++) {
            masked[i] = arguments[i] instanceof SingleFieldAppendingMarker marker && SENSITIVE_FIELDS.contains(marker.getFieldName())
                    ? marker.getFieldName() + "=" + MASK : arguments[i];
        }
        JsonWritingUtils.writeStringField(generator, getFieldName(), MessageFormatter.basicArrayFormat(event.getMessage(), masked));
    }

    private static boolean hasSensitive(Object[] arguments) {
        if (arguments == null) {
            return false;
        }
        for (Object argument : arguments) {
            if (argument instanceof SingleFieldAppendingMarker marker && SENSITIVE_FIELDS.contains(marker.getFieldName())) {
                return true;
            }
        }
        return false;
    }
}
