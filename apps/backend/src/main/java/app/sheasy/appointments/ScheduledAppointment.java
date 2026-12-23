package app.sheasy.appointments;

import java.time.Instant;
import java.util.UUID;

/** The columns of a scheduled appointment that the schedule conflicts need (PROFILE-05 rule 13), nothing more. No client = deleted (CLIENT-02). */
public record ScheduledAppointment(UUID id, UUID clientId, String clientName, String clientPhone, String serviceName,
                                   String source, Instant startsAt, Instant endsAt) {

    /** Client name and phone are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "ScheduledAppointment[***]";
    }
}
