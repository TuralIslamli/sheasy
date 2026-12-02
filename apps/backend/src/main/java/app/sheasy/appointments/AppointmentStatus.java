package app.sheasy.appointments;

/**
 * Appointment status. The constant names are the wire and database values ({@code no_show}), so no mapping is needed.
 * The transition matrix of APPT-01 rule 8 lives only in {@link #canMoveTo}.
 */
public enum AppointmentStatus {
    scheduled, completed, cancelled, no_show;

    /**
     * @param started {@code startsAt <= now}; only {@code scheduled -> completed | no_show} depends on it
     * @return whether {@code this -> to} is allowed; the same status is handled by the caller (200 without changes)
     */
    public boolean canMoveTo(AppointmentStatus to, boolean started) {
        return switch (this) {
            case scheduled -> to == cancelled || started && (to == completed || to == no_show);
            case completed -> to == no_show || to == scheduled;
            case no_show -> to == completed || to == scheduled;
            case cancelled -> false;
        };
    }
}
