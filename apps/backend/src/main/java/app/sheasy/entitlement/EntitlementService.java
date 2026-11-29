package app.sheasy.entitlement;

import java.sql.Timestamp;
import java.time.Clock;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/**
 * Feature switches and limits per business (data-models §12). A row overrides the feature default while
 * {@code valid_from ≤ now < coalesce(valid_until, ∞)}; outside that window, or without a row, the default applies.
 */
@Service
public class EntitlementService {

    private final JdbcTemplate jdbc;
    private final Clock clock;

    public EntitlementService(JdbcTemplate jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    public boolean isEnabled(UUID businessId, Feature feature) {
        return validRow(businessId, feature).map(Row::enabled).orElse(feature.defaultEnabled());
    }

    /**
     * The valid row's {@code limit_value}; {@code null} there means «not countable» (data-models §12) and is returned as
     * is, not replaced by the default. Without a valid row {@link Feature#defaultLimit()}.
     */
    public Integer limit(UUID businessId, Feature feature) {
        Optional<Row> row = validRow(businessId, feature);
        return row.isPresent() ? row.get().limitValue() : feature.defaultLimit();
    }

    private Optional<Row> validRow(UUID businessId, Feature feature) {
        Timestamp now = Timestamp.from(clock.instant());
        List<Row> rows = jdbc.query(
                "SELECT enabled, limit_value FROM business_entitlements WHERE business_id = ? AND feature_key = ? "
                        + "AND valid_from <= ? AND (valid_until IS NULL OR valid_until > ?)",
                (rs, row) -> new Row(rs.getBoolean("enabled"), rs.getObject("limit_value", Integer.class)),
                businessId, feature.key(), now, now);
        return rows.stream().findFirst();
    }

    private record Row(boolean enabled, Integer limitValue) {
    }
}
