package app.sheasy.services;

import java.math.BigDecimal;

/** Validated and normalized values of a create or update; {@code null} = property not sent (unchanged). */
public record ServiceChanges(String name, Integer durationMinutes, BigDecimal priceAmount, Boolean active, Boolean publicVisible) {
}
