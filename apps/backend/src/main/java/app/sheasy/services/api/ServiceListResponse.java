package app.sheasy.services.api;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** Response of {@code GET /v1/services}. */
public record ServiceListResponse(@Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<ServiceResponse> items) {
}
