package app.sheasy.clients;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Clients are created only through appointments (CLIENT-01, D-30). APPT-01 and BOOKING-02 call these methods in the
 * transaction that creates or changes the appointment ({@code MANDATORY}: a client must not outlive a failed
 * appointment). The caller passes the {@code businessId} of its own context and an already validated and normalized
 * name and phone.
 */
@Service
public class ClientResolver {

    private final JdbcTemplate jdbc;
    private final Clock clock;

    ClientResolver(JdbcTemplate jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    /**
     * Rule 1: a phone that already belongs to a client of the business links to that client and never overwrites its
     * name; without a phone (or with a new one) a new client is created.
     * <p>
     * Rule 2, concurrency: {@code INSERT … ON CONFLICT DO NOTHING RETURNING id} on the unique index
     * {@code (business_id, phone_number)}. A plain insert that catches the unique violation would leave the PostgreSQL
     * transaction aborted, and the appointment insert that follows in the same transaction would fail. Here a losing
     * insert waits for the winner to commit, returns no row, and the following {@code SELECT} (READ COMMITTED, new
     * snapshot per statement) sees the winner's row. With a {@code null} phone the partial index does not apply, so
     * the insert always succeeds.
     *
     * @return the id of the linked or new client
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public UUID findOrCreate(UUID businessId, String name, String phoneNumber) {
        Timestamp now = Timestamp.from(clock.instant());
        // Two attempts: a parallel PATCH can move the phone away between the losing insert and the select.
        for (int attempt = 0; attempt < 2; attempt++) {
            UUID id = UUID.randomUUID();
            List<UUID> inserted = jdbc.queryForList("INSERT INTO clients (id, business_id, name, phone_number, "
                    + "last_activity_at, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT "
                    + "(business_id, phone_number) WHERE phone_number IS NOT NULL DO NOTHING RETURNING id", UUID.class, id,
                    businessId, name, phoneNumber, now, now, now);
            if (!inserted.isEmpty()) {
                return id;
            }
            List<UUID> existing = jdbc.queryForList("SELECT id FROM clients WHERE business_id = ? AND phone_number = ?",
                    UUID.class, businessId, phoneNumber);
            if (!existing.isEmpty()) {
                return existing.get(0);
            }
        }
        throw new IllegalStateException("Client phone changed concurrently twice");
    }

    /** Rule 3, create: {@code last_activity_at = max(current, appointment created_at)}. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void onAppointmentCreated(UUID businessId, UUID clientId, Instant appointmentCreatedAt) {
        raiseLastActivity(businessId, clientId, appointmentCreatedAt);
    }

    /** Rule 3, status → {@code completed}: {@code last_activity_at = max(current, appointment starts_at)}. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void onAppointmentCompleted(UUID businessId, UUID clientId, Instant appointmentStartsAt) {
        raiseLastActivity(businessId, clientId, appointmentStartsAt);
    }

    /**
     * Status {@code completed} → another one, after the status is saved: release-1 §6.11 rule 6 from what is left,
     * {@code last_activity_at = max(last completed starts_at, last appointment created_at)}. No client: nothing to do.
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public void onAppointmentUncompleted(UUID businessId, UUID clientId) {
        jdbc.update("UPDATE clients c SET last_activity_at = (SELECT GREATEST(max(starts_at) FILTER (WHERE status = 'completed'), "
                + "max(created_at)) FROM appointments WHERE client_id = c.id AND business_id = c.business_id) "
                + "WHERE id = ? AND business_id = ?", clientId, businessId);
    }

    private void raiseLastActivity(UUID businessId, UUID clientId, Instant at) {
        jdbc.update("UPDATE clients SET last_activity_at = GREATEST(last_activity_at, ?) WHERE id = ? AND business_id = ?",
                Timestamp.from(at), clientId, businessId);
    }
}
