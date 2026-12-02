package app.sheasy.devices;

import app.sheasy.auth.AppLocale;
import java.util.UUID;

/** A device to push to, with its FCM token and the locale of its user (NOTIFY-02). Internal: never returned by the API. */
public record PushTarget(UUID id, String fcmToken, AppLocale locale) {

    /** The FCM token is a credential (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "PushTarget[***]";
    }
}
