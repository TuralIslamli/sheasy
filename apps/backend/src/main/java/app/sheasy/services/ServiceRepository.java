package app.sheasy.services;

import java.math.BigDecimal;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

/** SQL for {@code services} (data-models §7). Every statement is scoped by {@code businessId} and skips deleted rows. */
@Repository
class ServiceRepository {

    private static final String COLUMNS = "id, name, duration_minutes, price_amount, is_active, public_visible, created_at, updated_at";

    private static final RowMapper<ServiceView> VIEW = (rs, row) -> new ServiceView(rs.getObject("id", UUID.class),
            rs.getString("name"), rs.getInt("duration_minutes"), rs.getBigDecimal("price_amount"), rs.getBoolean("is_active"), rs.getBoolean("public_visible"),
            rs.getObject("created_at", OffsetDateTime.class).toInstant(), rs.getObject("updated_at", OffsetDateTime.class).toInstant());

    private final JdbcTemplate jdbc;

    ServiceRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    List<ServiceView> list(UUID businessId, boolean activeOnly) {
        return jdbc.query("SELECT " + COLUMNS + " FROM services WHERE business_id = ? AND deleted_at IS NULL"
                + (activeOnly ? " AND is_active" : "") + " ORDER BY created_at, id", VIEW, businessId);
    }

    /** @throws org.springframework.dao.DuplicateKeyException the name is taken (unique index {@code services_business_name_uq}) */
    void insert(UUID businessId, UUID id, ServiceChanges values, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, public_visible, "
                        + "created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", id, businessId, values.name(),
                values.durationMinutes(), values.priceAmount(), values.active(), values.publicVisible(), timestamp, timestamp);
    }

    /**
     * Inserts an active service hidden from the public page (D-107) unless a non-deleted one with the same name (az_fold, TECH-07) exists. Never throws on a
     * name conflict (a thrown error would abort the caller's transaction).
     *
     * @return {@code true} when the row was inserted
     */
    boolean insertIfAbsent(UUID businessId, UUID id, String name, int durationMinutes, BigDecimal priceAmount, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        return jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, public_visible, "
                        + "created_at, updated_at) VALUES (?, ?, ?, ?, ?, true, false, ?, ?) ON CONFLICT (business_id, az_fold(name)) WHERE deleted_at IS NULL DO NOTHING",
                id, businessId, name, durationMinutes, priceAmount, timestamp, timestamp) == 1;
    }

    /** Empty when there is no such non-deleted service; never throws on 0 rows. */
    Optional<UUID> findIdByName(UUID businessId, String name) {
        return jdbc.queryForList("SELECT id FROM services WHERE business_id = ? AND az_fold(name) = az_fold(?) AND deleted_at IS NULL",
                UUID.class, businessId, name).stream().findFirst();
    }

    /** The per-business lock (data-models §3), released at the end of the surrounding transaction. */
    void lockBusiness(UUID businessId) {
        jdbc.queryForList("SELECT id FROM businesses WHERE id = ? FOR UPDATE", UUID.class, businessId);
    }

    /** Applies the properties that are not {@code null}. @throws org.springframework.dao.DuplicateKeyException the name is taken */
    Optional<ServiceView> update(UUID businessId, UUID id, ServiceChanges values, Instant now) {
        return jdbc.query("UPDATE services SET name = COALESCE(?, name), duration_minutes = COALESCE(?, duration_minutes), "
                        + "price_amount = COALESCE(?, price_amount), is_active = COALESCE(?, is_active), "
                        + "public_visible = COALESCE(?, public_visible), updated_at = ? "
                        + "WHERE id = ? AND business_id = ? AND deleted_at IS NULL RETURNING " + COLUMNS, VIEW,
                values.name(), values.durationMinutes(), values.priceAmount(), values.active(), values.publicVisible(), Timestamp.from(now), id,
                businessId).stream().findFirst();
    }

    /** @return {@code false} when there is no such non-deleted service in this business */
    boolean softDelete(UUID businessId, UUID id, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        return jdbc.update("UPDATE services SET deleted_at = ?, updated_at = ? WHERE id = ? AND business_id = ? AND deleted_at IS NULL",
                timestamp, timestamp, id, businessId) == 1;
    }

    Optional<ServiceView> find(UUID businessId, UUID id) {
        return jdbc.query("SELECT " + COLUMNS + " FROM services WHERE id = ? AND business_id = ? AND deleted_at IS NULL", VIEW,
                id, businessId).stream().findFirst();
    }
}
