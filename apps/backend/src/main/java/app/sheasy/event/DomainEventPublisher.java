package app.sheasy.event;

import static java.util.Map.entry;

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
 * checked against {@link #CATALOG}, and so are the types and formats of the values (F-4): properties never carry names,
 * phones, emails, notes, labels, IPs or tokens.
 */
@Service
public class DomainEventPublisher {

    static final int SCHEMA_VERSION = 1;

    /**
     * Catalog R1 ({@code schema_version = 1}): event type → property key → allowed value (Leyla PROFILE-06 F-4). Mirrors
     * data-models §13; values are enums, integers, booleans or money strings, never free text.
     */
    static final Map<String, Map<String, PropertyRule>> CATALOG = Map.ofEntries(
            entry("account.created", Map.of("method", PropertyRule.oneOf("email", "google", "apple"))),
            entry("user.signed_in", Map.of("method", PropertyRule.oneOf("email", "google", "apple"),
                    "isNewUser", PropertyRule.BOOLEAN)),
            entry("onboarding.completed", Map.of()),
            entry("slug.changed", Map.of()),
            entry("working_hours.updated", Map.of("workingDays", PropertyRule.INTEGER, "breaks", PropertyRule.INTEGER)),
            entry("day_off.created", Map.of("days", PropertyRule.INTEGER)),
            entry("special_day.saved", Map.of("breaks", PropertyRule.INTEGER)),
            entry("service.created", Map.of("durationMinutes", PropertyRule.INTEGER, "priceAmount", PropertyRule.MONEY)),
            entry("client.deleted", Map.of()),
            entry("appointment.created", Map.of("source", PropertyRule.oneOf("manual"), "durationMinutes", PropertyRule.INTEGER)),
            entry("appointment.status_changed", Map.of("from", PropertyRule.STATUS, "to", PropertyRule.STATUS,
                    "source", PropertyRule.oneOf("manual", "online"))),
            entry("booking.created", Map.of("source", PropertyRule.oneOf("online"), "durationMinutes", PropertyRule.INTEGER,
                    "leadTimeMinutes", PropertyRule.INTEGER)));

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
     * @throws IllegalArgumentException for an event type, a property key or a property value outside the catalog
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public void publish(UUID businessId, UUID actorUserId, String eventType, UUID entityId, Map<String, ?> properties) {
        Objects.requireNonNull(businessId, "businessId");
        Objects.requireNonNull(properties, "properties");
        Map<String, PropertyRule> allowed = CATALOG.get(eventType);
        if (allowed == null) {
            throw new IllegalArgumentException("Unknown event type: " + eventType);
        }
        properties.forEach((key, value) -> {
            PropertyRule rule = allowed.get(key);
            if (rule == null) {
                // Key only, never the value (it could be PII put there by mistake).
                throw new IllegalArgumentException("Property '" + key + "' is not allowed for " + eventType);
            }
            if (!rule.accepts(value)) {
                throw new IllegalArgumentException("Property '" + key + "' of " + eventType + " has an invalid value");
            }
        });
        jdbc.update("INSERT INTO domain_events (id, business_id, actor_user_id, event_type, entity_id, properties, "
                        + "schema_version, occurred_at) VALUES (?, ?, ?, ?, ?, ?::jsonb, ?, ?)",
                UUID.randomUUID(), businessId, actorUserId, eventType, entityId, objectMapper.writeValueAsString(properties),
                SCHEMA_VERSION, Timestamp.from(clock.instant()));
    }

    /** Allowed value of one property. Messages never contain the value. */
    interface PropertyRule {

        PropertyRule BOOLEAN = value -> value instanceof Boolean;
        PropertyRule INTEGER = value -> value instanceof Integer || value instanceof Long || value instanceof Short;
        /** Decimal string with 2 decimals, 0.00–99999.99 ({@code "30.00"}). */
        PropertyRule MONEY = value -> value instanceof String text && text.matches("^\\d{1,5}\\.\\d{2}$");
        PropertyRule STATUS = oneOf("scheduled", "completed", "cancelled", "no_show");

        boolean accepts(Object value);

        static PropertyRule oneOf(String... values) {
            Set<String> allowed = Set.of(values);
            return value -> value instanceof String text && allowed.contains(text);
        }
    }
}
