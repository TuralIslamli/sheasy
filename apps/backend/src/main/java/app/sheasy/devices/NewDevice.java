package app.sheasy.devices;

/** Validated {@code RegisterDeviceRequest} (NOTIFY-01 rule 1). {@code appVersion} is already normalized, or {@code null}. */
public record NewDevice(String fcmToken, String platform, String appVersion) {

    /** The FCM token is a credential (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "NewDevice[***]";
    }
}
