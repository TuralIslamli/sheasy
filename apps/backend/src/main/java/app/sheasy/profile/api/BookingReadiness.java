package app.sheasy.profile.api;

import app.sheasy.profile.MissingReadiness;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** {@code BookingReadiness}: {@code ready = missing.isEmpty()}. */
public record BookingReadiness(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean ready,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<MissingReadiness> missing) {

    static BookingReadiness of(List<MissingReadiness> missing) {
        return new BookingReadiness(missing.isEmpty(), missing);
    }
}
