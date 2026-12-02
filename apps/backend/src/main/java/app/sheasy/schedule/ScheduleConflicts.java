package app.sheasy.schedule;

import app.sheasy.appointments.ScheduledAppointment;
import java.time.LocalDate;
import java.util.List;

/** Result of {@code GET /v1/me/schedule-conflicts}: effective range, number of all conflicts, the first 100 by start. */
public record ScheduleConflicts(LocalDate from, LocalDate to, int total, List<Conflict> items) {

    /** {@code reason} = {@code day_off} | {@code outside_working_hours}. */
    public record Conflict(ScheduledAppointment appointment, String reason) {

        /** The appointment carries the client's name and phone (SECURITY.md): never printed. */
        @Override
        public String toString() {
            return "Conflict[***]";
        }
    }

    @Override
    public String toString() {
        return "ScheduleConflicts[***]";
    }
}
