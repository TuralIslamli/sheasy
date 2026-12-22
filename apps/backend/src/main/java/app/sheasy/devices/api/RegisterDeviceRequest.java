package app.sheasy.devices.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.devices.NewDevice;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * {@code RegisterDeviceRequest} (NOTIFY-01 rule 1). Properties are read as raw JSON values, so {@code null} and a value
 * of the wrong JSON type are {@code 400 VALIDATION_ERROR} (never coerced, never {@code 500}).
 */
@Schema(name = "RegisterDeviceRequest", requiredProperties = {"fcmToken", "platform"})
public record RegisterDeviceRequest(
        @Schema(type = "string", minLength = 20, maxLength = 4096) Object fcmToken,
        @Schema(type = "string", allowableValues = {"ios", "android"}) Object platform,
        @Schema(type = "string", maxLength = 32, example = "1.0.0+12") Object appVersion) {

    private static final Pattern WHITESPACE = Pattern.compile("\\s+", Pattern.UNICODE_CHARACTER_CLASS);
    private static final Set<String> PLATFORMS = Set.of("ios", "android");
    /** TECH-10 (Leyla NOTIFY-01 F-4): FCM tokens are base64url with {@code :}; only visible ASCII 0x21–0x7E. */
    private static final Pattern TOKEN = Pattern.compile("[\\x21-\\x7E]+");

    /** @throws app.sheasy.common.error.ApiException {@code 400 VALIDATION_ERROR} with one entry per invalid property */
    NewDevice toNewDevice() {
        FieldErrors errors = new FieldErrors();
        String token = null;
        if (fcmToken == null) {
            errors.add("fcmToken", "required");
        } else if (!(fcmToken instanceof String text)) {
            errors.add("fcmToken", "format");
        } else {
            int length = text.codePointCount(0, text.length());
            if (length < 20 || length > 4096) {
                errors.add("fcmToken", length < 20 ? "too_short" : "too_long");
            } else if (!TOKEN.matcher(text).matches()) {
                errors.add("fcmToken", "pattern");
            } else {
                token = text;
            }
        }
        String validPlatform = null;
        if (platform == null) {
            errors.add("platform", "required");
        } else if (!(platform instanceof String text)) {
            errors.add("platform", "format");
        } else if (PLATFORMS.contains(text)) {
            validPlatform = text;
        } else {
            errors.add("platform", "enum");
        }
        String version = null;
        if (appVersion instanceof String text) {
            // Collapse whitespace first, then strip (NBSP); a blank version is stored as «none».
            String normalized = WHITESPACE.matcher(text).replaceAll(" ").strip();
            if (normalized.codePointCount(0, normalized.length()) > 32) {
                errors.add("appVersion", "too_long");
            } else if (!normalized.isEmpty()) {
                version = normalized;
            }
        } else if (appVersion != null) {
            errors.add("appVersion", "format");
        }
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        return new NewDevice(token, validPlatform, version);
    }

    /** The FCM token is a credential (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "RegisterDeviceRequest[***]";
    }
}
