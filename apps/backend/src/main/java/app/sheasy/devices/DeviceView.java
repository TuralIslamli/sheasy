package app.sheasy.devices;

import java.time.Instant;
import java.util.UUID;

/** A registered device without its FCM token (NOTIFY-01 rule 5). */
public record DeviceView(UUID id, String platform, Instant createdAt, Instant lastSeenAt) {
}
