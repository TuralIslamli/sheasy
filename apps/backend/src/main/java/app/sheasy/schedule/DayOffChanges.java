package app.sheasy.schedule;

import java.time.LocalDate;

/**
 * Validated values of a create ({@code startDate} and {@code endDate} set) or a patch ({@code null} = unchanged;
 * {@code setLabel} tells whether {@code label} was sent, {@code null} clears it).
 */
public record DayOffChanges(LocalDate startDate, LocalDate endDate, boolean setLabel, String label) {

    /** The label is never logged (PROFILE-05 rule 3). */
    @Override
    public String toString() {
        return "DayOffChanges[***]";
    }
}
