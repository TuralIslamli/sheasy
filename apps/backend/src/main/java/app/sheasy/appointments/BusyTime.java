package app.sheasy.appointments;

import java.time.Instant;

/** {@code [startsAt, endsAt)} of a non-cancelled appointment, without id or client data (BOOKING-01 slots). */
public record BusyTime(Instant startsAt, Instant endsAt) {
}
