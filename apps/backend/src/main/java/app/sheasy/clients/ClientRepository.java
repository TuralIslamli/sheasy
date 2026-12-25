package app.sheasy.clients;

import java.sql.Timestamp;
import java.text.Normalizer;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

/**
 * SQL for {@code clients} and the client's {@code appointments} (data-models §8–9). Every statement is scoped by
 * {@code businessId} and parameterized; the only concatenated parts are fixed SQL fragments.
 */
@Repository
class ClientRepository {

    /** Derived fields (rule 6) are computed only for the rows of the requested page. */
    private static final String SELECT = "SELECT c.id, c.name, c.phone_number, c.notes, c.created_at, c.updated_at, "
            + "COALESCE(a.visits, 0) AS visits, a.last_visit, a.next_at, COALESCE(a.spent, 0) AS spent "
            + "FROM clients c LEFT JOIN LATERAL (SELECT count(*) FILTER (WHERE status = 'completed') AS visits, "
            + "max(starts_at) FILTER (WHERE status = 'completed') AS last_visit, "
            + "min(starts_at) FILTER (WHERE status = 'scheduled' AND starts_at > ?) AS next_at, "
            + "sum(price_amount) FILTER (WHERE status = 'completed') AS spent FROM appointments WHERE client_id = c.id AND business_id = c.business_id) a ON true ";

    private static final RowMapper<ClientView> CLIENT = (rs, row) -> new ClientView(rs.getObject("id", UUID.class),
            rs.getString("name"), rs.getString("phone_number"), rs.getString("notes"), rs.getInt("visits"),
            instant(rs.getObject("last_visit", OffsetDateTime.class)), instant(rs.getObject("next_at", OffsetDateTime.class)),
            rs.getBigDecimal("spent").setScale(2), rs.getObject("created_at", OffsetDateTime.class).toInstant(),
            rs.getObject("updated_at", OffsetDateTime.class).toInstant());

    private static final RowMapper<AppointmentView> APPOINTMENT = (rs, row) -> new AppointmentView(
            rs.getObject("id", UUID.class), rs.getObject("client_id", UUID.class), rs.getString("client_name"),
            rs.getString("client_phone"), rs.getObject("service_id", UUID.class), rs.getString("service_name"),
            rs.getInt("duration_minutes"), rs.getBigDecimal("price_amount"),
            rs.getObject("starts_at", OffsetDateTime.class).toInstant(), rs.getObject("ends_at", OffsetDateTime.class).toInstant(),
            rs.getString("status"), rs.getString("source"), rs.getString("booked_name"), rs.getString("notes"),
            rs.getObject("created_at", OffsetDateTime.class).toInstant(), rs.getObject("updated_at", OffsetDateTime.class).toInstant(), rs.getBoolean("unseen"));

    private static final Pattern LETTER = Pattern.compile("\\p{L}");
    private static final Pattern NOT_NAME = Pattern.compile("[0-9+()]");

    private final JdbcTemplate jdbc;

    ClientRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** @param query {@code null} = no search; the caller has already checked its length */
    Paged<ClientView> list(UUID businessId, String query, int page, int size, Instant now) {
        StringBuilder where = new StringBuilder("c.business_id = ?");
        List<Object> filter = new ArrayList<>(List.of(businessId));
        if (query != null) {
            query = Normalizer.normalize(query, Normalizer.Form.NFC); // names are stored in NFC (TECH-48)
            query = query.replaceAll("[\u2018\u2019\u02BC]", "'"); // as in stored names (D-81, TECH-50)
            // Rule 5: name substring, case-insensitive; phone substring only when at least 3 digits remain after dropping one leading 0.
            // D-71: a leading 0 is the national trunk prefix (055 111 22 33), the stored number has +994 instead.
            String digits = query.replaceAll("[^0-9]", "").replaceFirst("^0", "");
            if (digits.length() < 3) {
                where.append(" AND az_fold(c.name) LIKE az_fold(?) ESCAPE '\\'");
                filter.add(like(query));
            } else if (LETTER.matcher(query).find()) {
                // D-128: letters and digits must both match. The name part is the query without digits and phone punctuation.
                where.append(" AND az_fold(c.name) LIKE az_fold(?) ESCAPE '\\' AND c.phone_number LIKE ?");
                filter.add(like(NOT_NAME.matcher(query).replaceAll(" ").replaceAll("\\s+", " ")
                        .replaceAll("^[ -]+|[ -]+$", "")));
                filter.add("%" + digits + "%");
            } else {
                where.append(" AND (az_fold(c.name) LIKE az_fold(?) ESCAPE '\\' OR c.phone_number LIKE ?)");
                filter.add(like(query));
                filter.add("%" + digits + "%");
            }
        }
        int total = jdbc.queryForObject("SELECT count(*) FROM clients c WHERE " + where, Integer.class, filter.toArray());
        List<Object> args = new ArrayList<>(List.of(Timestamp.from(now)));
        args.addAll(filter);
        args.add(size);
        args.add((long) page * size);
        List<ClientView> items = jdbc.query(SELECT + "WHERE " + where
                + " ORDER BY c.last_activity_at DESC, c.name COLLATE az, c.id LIMIT ? OFFSET ?", CLIENT, args.toArray());
        return new Paged<>(items, page, size, total);
    }

    Optional<ClientView> find(UUID businessId, UUID id, Instant now) {
        return jdbc.query(SELECT + "WHERE c.business_id = ? AND c.id = ?", CLIENT, Timestamp.from(now), businessId, id)
                .stream().findFirst();
    }

    /**
     * Applies the sent properties in one statement (no surrounding transaction needed).
     *
     * @return {@code false} when there is no such client in this business
     * @throws org.springframework.dao.DuplicateKeyException the phone belongs to another client of the business
     */
    boolean update(UUID businessId, UUID id, ClientChanges changes, Instant now) {
        return jdbc.update("UPDATE clients SET name = COALESCE(?, name), "
                        + "phone_number = CASE WHEN ? THEN ?::varchar ELSE phone_number END, "
                        + "notes = CASE WHEN ? THEN ?::varchar ELSE notes END, updated_at = ? WHERE id = ? AND business_id = ?",
                changes.name(), changes.setPhone(), changes.phoneNumber(), changes.setNotes(), changes.notes(),
                Timestamp.from(now), id, businessId) == 1;
    }

    /** The row lock of a client that is about to be deleted: a parallel PATCH waits and then finds no client. */
    void lock(UUID businessId, UUID id) {
        jdbc.queryForList("SELECT id FROM clients WHERE business_id = ? AND id = ? FOR UPDATE", UUID.class, businessId, id);
    }

    /**
     * CLIENT-02 rules 1–5: deletes the client and clears its data in its appointments and in the online bookings made with
     * its phone, also those moved to another client.
     *
     * @param phoneHash {@code null} when the client has no phone: matches no booking
     */
    void delete(UUID businessId, UUID id, String phoneHash, Instant now) {
        Timestamp timestamp = Timestamp.from(now);
        jdbc.update("UPDATE appointments SET booked_name = NULL, updated_at = ? WHERE business_id = ? AND booked_name IS NOT NULL "
                        + "AND id IN (SELECT appointment_id FROM online_bookings WHERE business_id = ? AND client_phone_hash = ?)",
                timestamp, businessId, businessId, phoneHash);
        jdbc.update("UPDATE online_bookings SET client_phone_hash = NULL WHERE business_id = ? AND (client_phone_hash = ? "
                        + "OR appointment_id IN (SELECT id FROM appointments WHERE business_id = ? AND client_id = ?))",
                businessId, phoneHash, businessId, id);
        jdbc.update("UPDATE appointments SET client_id = NULL, booked_name = NULL, notes = NULL, updated_at = ? "
                + "WHERE business_id = ? AND client_id = ?", timestamp, businessId, id);
        jdbc.update("DELETE FROM clients WHERE business_id = ? AND id = ?", businessId, id);
    }

    Optional<UUID> findIdByPhone(UUID businessId, String phoneNumber) {
        return jdbc.queryForList("SELECT id FROM clients WHERE business_id = ? AND phone_number = ?", UUID.class,
                businessId, phoneNumber).stream().findFirst();
    }

    boolean exists(UUID businessId, UUID id) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM clients WHERE business_id = ? AND id = ?)", Boolean.class, businessId, id));
    }

    Paged<AppointmentView> appointments(UUID businessId, UUID clientId, int page, int size) {
        int total = jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ? AND client_id = ?",
                Integer.class, businessId, clientId);
        List<AppointmentView> items = jdbc.query("SELECT a.id, a.client_id, c.name AS client_name, c.phone_number AS client_phone, "
                + "a.service_id, a.service_name, a.duration_minutes, a.price_amount, a.starts_at, a.ends_at, a.status, a.source, "
                + "a.booked_name, a.notes, a.created_at, a.updated_at, a.source = 'online' AND a.seen_at IS NULL AS unseen "
                + "FROM appointments a JOIN clients c ON c.id = a.client_id "
                + "WHERE a.business_id = ? AND a.client_id = ? ORDER BY a.starts_at DESC, a.id LIMIT ? OFFSET ?", APPOINTMENT,
                businessId, clientId, size, (long) page * size);
        return new Paged<>(items, page, size, total);
    }

    private static String like(String part) {
        return "%" + part.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%";
    }

    private static Instant instant(OffsetDateTime value) {
        return value == null ? null : value.toInstant();
    }
}
