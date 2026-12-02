package app.sheasy.devices.api;

import app.sheasy.common.error.ErrorResponse;
import app.sheasy.devices.DeviceService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** Push registrations (NOTIFY-01, specs/api.openapi.yaml 0.5.0 tag Devices). Devices belong to the user, not the business. */
@Tag(name = "Devices")
@RestController
public class DevicesController {

    private static final String JSON = MediaType.APPLICATION_JSON_VALUE;

    private final DeviceService service;

    public DevicesController(DeviceService service) {
        this.service = service;
    }

    @Operation(operationId = "registerDevice", summary = "Register or refresh an FCM token for the current user (upsert by fcmToken)")
    @ApiResponse(responseCode = "200", description = "Registered", content = @Content(mediaType = JSON, schema = @Schema(implementation = DeviceResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/devices", consumes = JSON, produces = JSON)
    public DeviceResponse register(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                   @RequestBody RegisterDeviceRequest request) {
        return DeviceResponse.of(service.register(user.userId(), request.toNewDevice()));
    }

    @Operation(operationId = "deleteDevice", summary = "Unregister a device (stop push to it). Idempotent.")
    @ApiResponse(responseCode = "204", description = "Deleted (or did not exist)")
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @DeleteMapping(path = "/v1/devices/{deviceId}", produces = JSON)
    public ResponseEntity<Void> delete(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                       @PathVariable("deviceId") UUID deviceId) {
        service.delete(user.userId(), deviceId);
        return ResponseEntity.noContent().build();
    }
}
