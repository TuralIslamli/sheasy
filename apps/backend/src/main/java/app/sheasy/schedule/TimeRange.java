package app.sheasy.schedule;

import java.time.LocalTime;

/** Half-open local time range {@code [start, end)} (Asia/Baku), {@code start < end}. */
public record TimeRange(LocalTime start, LocalTime end) {
}
