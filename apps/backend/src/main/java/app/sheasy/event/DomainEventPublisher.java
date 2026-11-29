package app.sheasy.event;

import java.sql.Timestamp;
import java.time.Clock;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

/**
 * Appends a row to {@code domain_events} in the caller's transaction (release-1 §6.19, data-models §13): if the change
 * rolls back, so does the event. Calling outside a transaction is a programming error
 * ({@link org.springframework.transaction.IllegalTransactionStateException}). Event types and property keys are
 * checked against {@link #CATALOG}; properties never carry names, phones, emails, notes, labels, IPs or tokens.
 */
@Service
public class DomainEventPublisher {

    static final int SCHEMA_VERSION = 1;

    /** Catalog R1 ({@code schema_version = 1}): event type → allowed property keys. Mirrors data-models §13. */
    static final Map<String, Set<String>> CATALOG = Map.of(
            "account.created", Set.of("method"),
            "user.signed_in", Set.of("method", "isNewUser"),
            "onboarding.completed", Set.of(),
            "slug.changed", Set.of(),
            "working_hours.updated", Set.of("workingDays", "breaks"),
            "day_off.created", Set.of("days"),
            "service.created", Set.of("durationMinutes", "priceAmount"),
            "appointment.created", Set.of("source", "durationMinutes"),
            "appointment.status_changed", Set.of("from", "to", "source"),
            "booking.created", Set.of("source", "durationMinutes", "leadTimeMinutes"));

    private final JdbcTemplate jdbc;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    public DomainEventPublisher(JdbcTemplate jdbc, ObjectMapper objectMapper, Clock clock) {
        this.jdbc = jdbc;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    /**
     * @param actorUserId {@code null} for public (client) actions
     * @param entityId    {@code null} when the event type has no entity
     * @throws IllegalArgumentException for an event type or a property key outside the catalog
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public void publish(UUID businessId, UUID actorUserId, String eventType, UUID entityId, Map<String, ?> properties) {
        Objects.requireNonNull(businessId, "businessId");
        Objects.requireNonNull(properties, "properties");
        Set<String> allowed = CATALOG.get(eventType);
        if (allowed == null) {
            throw new IllegalArgumentException("Unknown event type: " + eventType);
        }
        for (String key : properties.keySet()) {
            if (!allowed.contains(key)) {
                // Key only, never the value (it could be PII put there by mistake).
                throw new IllegalArgumentException("Property '" + key + "' is not allowed for " + eventType);
            }
        }
        jdbc.update("INSERT INTO domain_events (id, business_id, actor_user_id, event_type, entity_id, properties, "
                        + "schema_version, occurred_at) VALUES (?, ?, ?, ?, ?, ?::jsonb, ?, ?)",
                UUID.randomUUID(), businessId, actorUserId, eventType, entityId, objectMapper.writeValueAsString(properties),
                SCHEMA_VERSION, Timestamp.from(clock.instant()));
    }
}
