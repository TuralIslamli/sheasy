package app.sheasy.schedule;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/** One day-off range of a business, both dates inclusive, local Asia/Baku (data-models §6.3). */
public record DayOffView(UUID id, LocalDate startDate, LocalDate endDate, String label, Instant createdAt, Instant updatedAt) {

    boolean covers(LocalDate date) {
        return !date.isBefore(startDate) && !date.isAfter(endDate);
    }

    /** The label is visible to the master only and never logged (PROFILE-05 rule 3). */
    @Override
    public String toString() {
        return "DayOffView[***]";
    }
}
