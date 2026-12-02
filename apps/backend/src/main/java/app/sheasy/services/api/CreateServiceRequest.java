package app.sheasy.services.api;

import io.swagger.v3.oas.annotations.media.Schema;

/** {@code CreateServiceRequest}: {@code name}, {@code durationMinutes} and {@code priceAmount} are required. */
@Schema(requiredProperties = {"name", "durationMinutes", "priceAmount"})
public class CreateServiceRequest extends ServiceRequest {
}
