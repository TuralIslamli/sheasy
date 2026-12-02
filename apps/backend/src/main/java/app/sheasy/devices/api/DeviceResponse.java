package app.sheasy.devices.api;

import app.sheasy.devices.DeviceView;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

/** {@code Device} of specs/api.openapi.yaml 0.5.0. Has no {@code fcmToken}. */
@Schema(name = "Device")
public record DeviceResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"ios", "android"}) String platform,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant lastSeenAt) {

    static DeviceResponse of(DeviceView view) {
        return new DeviceResponse(view.id(), view.platform(), view.createdAt(), view.lastSeenAt());
    }
}
