package app.sheasy.schedule.api;

import io.swagger.v3.oas.annotations.media.Schema;

/** {@code CreateDayOffRequest}: {@code startDate} and {@code endDate} are required. */
@Schema(requiredProperties = {"startDate", "endDate"})
public class CreateDayOffRequest extends DayOffRequest {
}
