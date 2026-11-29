package app.sheasy.schema;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.support.IntegrationTest;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.transaction.support.TransactionTemplate;

/** AC "Flyway creates all 11 R1 tables with constraints from specs/data-models.md". */
class SchemaMigrationTest extends IntegrationTest {

    private static final List<String> R1_TABLES = List.of("users", "master_profiles", "master_slugs", "working_days",
            "working_breaks", "days_off", "services", "clients", "appointments", "online_bookings", "devices");

    @Autowired
    TransactionTemplate tx;

    @Test
    void createsAllR1Tables() {
        List<String> tables = jdbc.queryForList(
                "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' "
                        + "AND table_type = 'BASE TABLE' AND table_name <> 'flyway_schema_history'", String.class);
        assertThat(tables).containsExactlyInAnyOrderElementsOf(R1_TABLES);
    }

    @Test
    void usersHaveTermsColumnsAndDefaults() {
        assertThat(columns("users")).contains("terms_accepted_at", "terms_version", "privacy_policy_version",
                "password_changed_at", "subscription_tier", "locale").doesNotContain("email");
        UUID id = createUser();
        assertThat(jdbc.queryForMap("SELECT locale, status, subscription_tier FROM users WHERE id = ?", id))
                .containsEntry("locale", "az").containsEntry("status", "active").containsEntry("subscription_tier", "free");
    }

    @Test
    void onlineBookingsStorePhoneHashOnly() {
        assertThat(columns("online_bookings")).contains("client_phone_hash", "ip_hash", "device_hash")
                .doesNotContain("client_phone");
    }

    @Test
    void masterDefaultsAreBakuAndAzn() {
        assertThat(columnDefault("master_profiles", "timezone")).contains("Asia/Baku");
        assertThat(columnDefault("services", "currency")).contains("AZN");
        assertThat(columnDefault("appointments", "currency")).contains("AZN");
    }

    @Test
    void createsSpecIndexes() {
        List<String> indexes = jdbc.queryForList("SELECT indexname FROM pg_indexes WHERE schemaname = 'public'", String.class);
        assertThat(indexes).contains("users_phone_number_uq", "master_profiles_user_id_uq", "master_profiles_slug_uq",
                "master_slugs_master_created_idx", "master_slugs_manual_idx", "working_breaks_master_weekday_start_idx",
                "days_off_master_end_date_idx", "services_master_name_uq", "services_master_created_idx",
                "clients_master_phone_uq", "clients_master_last_activity_idx", "appointments_master_starts_idx",
                "appointments_master_starts_active_idx", "appointments_client_starts_idx",
                "appointments_master_created_online_idx", "online_bookings_phone_created_idx",
                "online_bookings_master_phone_idx", "online_bookings_device_created_idx",
                "online_bookings_master_ip_created_idx", "online_bookings_master_created_idx",
                "devices_fcm_token_md5_uq", "devices_user_last_seen_idx");
    }

    /** Each statement runs after a valid master fixture and must be rejected by a CHECK / FK / UNIQUE. */
    @ParameterizedTest
    @ValueSource(strings = {
            "UPDATE users SET phone_number = '+99450123456' WHERE id = :user",
            "UPDATE users SET locale = 'de' WHERE id = :user",
            "UPDATE users SET subscription_tier = 'gold' WHERE id = :user",
            "UPDATE master_profiles SET sectors = '{manicure,manicure}' WHERE id = :master",
            "UPDATE master_profiles SET sectors = '{unknown}' WHERE id = :master",
            "UPDATE master_profiles SET timezone = 'Europe/Moscow' WHERE id = :master",
            "UPDATE master_profiles SET buffer_minutes = 7 WHERE id = :master",
            "UPDATE master_profiles SET display_name = 'A' WHERE id = :master",
            "INSERT INTO master_slugs (slug, source) VALUES ('ab--cd', 'manual')",
            "INSERT INTO master_slugs (slug, source) VALUES ('-abc', 'manual')",
            "INSERT INTO master_slugs (slug, source) VALUES ('Abc', 'manual')",
            "INSERT INTO master_slugs (slug, source) VALUES ('abc', 'import')",
            "INSERT INTO working_days (master_id, weekday, start_time, end_time) VALUES (:master, 8, '09:00', '18:00')",
            "INSERT INTO working_days (master_id, weekday, start_time, end_time) VALUES (:master, 2, '09:10', '18:00')",
            "INSERT INTO working_days (master_id, weekday, start_time, end_time) VALUES (:master, 2, '18:00', '09:00')",
            "INSERT INTO working_days (master_id, weekday, start_time, end_time) VALUES (:master, 2, '09:00', '24:00')",
            "INSERT INTO working_breaks (id, master_id, weekday, start_time, end_time) VALUES (gen_random_uuid(), :master, 3, '12:00', '13:00')",
            "INSERT INTO days_off (id, master_id, start_date, end_date) VALUES (gen_random_uuid(), :master, '2027-01-02', '2027-01-01')",
            "INSERT INTO days_off (id, master_id, start_date, end_date) VALUES (gen_random_uuid(), :master, '2027-01-01', '2028-01-05')",
            "INSERT INTO services (id, master_id, name, duration_minutes, price_amount, currency) VALUES (gen_random_uuid(), :master, 'X', 30, 10, 'USD')",
            "INSERT INTO services (id, master_id, name, duration_minutes, price_amount) VALUES (gen_random_uuid(), :master, 'X', 10, 10)",
            "INSERT INTO services (id, master_id, name, duration_minutes, price_amount) VALUES (gen_random_uuid(), :master, 'X', 30, 10001)",
            "INSERT INTO clients (id, master_id, name) VALUES (gen_random_uuid(), :master, 'A')",
            "INSERT INTO clients (id, master_id, name, phone_number) VALUES (gen_random_uuid(), :master, 'Aysel', '0501234567')",
            "INSERT INTO appointments (id, master_id, client_id, service_name, duration_minutes, starts_at, ends_at, source) "
                    + "VALUES (gen_random_uuid(), :master, :client, 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:45:00Z', 'manual')",
            "INSERT INTO appointments (id, master_id, client_id, service_name, duration_minutes, starts_at, ends_at, source) "
                    + "VALUES (gen_random_uuid(), :master, :client, 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'phone')",
            "INSERT INTO appointments (id, master_id, client_id, service_name, duration_minutes, starts_at, ends_at, source, status) "
                    + "VALUES (gen_random_uuid(), :master, :client, 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual', 'done')",
            "INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (gen_random_uuid(), :user, 'token-token-token-token', 'web')"
    })
    void rejectsRowsViolatingSpecConstraints(String statement) {
        assertThatThrownBy(() -> tx.executeWithoutResult(status -> {
            Fixture fixture = fixture();
            jdbc.update(fixture.bind(statement));
        })).isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void acceptsValidScheduleAppointmentAndLongFcmToken() {
        tx.executeWithoutResult(status -> {
            Fixture f = fixture();
            jdbc.update(f.bind("INSERT INTO working_days (master_id, weekday, start_time, end_time) VALUES (:master, 1, '09:00', '18:00')"));
            jdbc.update(f.bind("INSERT INTO working_breaks (id, master_id, weekday, start_time, end_time) VALUES (gen_random_uuid(), :master, 1, '13:00', '14:00')"));
            jdbc.update(f.bind("INSERT INTO appointments (id, master_id, client_id, service_name, duration_minutes, starts_at, ends_at, source) "
                    + "VALUES (gen_random_uuid(), :master, :client, 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')"));
            jdbc.update(f.bind("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (gen_random_uuid(), :user, repeat('a', 4096), 'ios')"));
            status.setRollbackOnly();
        });
    }

    @Test
    void accountDeletionCascadesAndKeepsSlugReserved() {
        tx.executeWithoutResult(status -> {
            Fixture f = fixture();
            jdbc.update("DELETE FROM users WHERE id = ?", f.user);
            assertThat(jdbc.queryForObject("SELECT count(*) FROM master_profiles WHERE id = ?", Integer.class, f.master)).isZero();
            assertThat(jdbc.queryForObject("SELECT count(*) FROM clients WHERE id = ?", Integer.class, f.client)).isZero();
            assertThat(jdbc.queryForObject("SELECT count(*) FROM master_slugs WHERE slug = ? AND master_id IS NULL",
                    Integer.class, f.slug)).isEqualTo(1);
            status.setRollbackOnly();
        });
    }

    private Fixture fixture() {
        UUID user = createUser();
        UUID master = UUID.randomUUID();
        UUID client = UUID.randomUUID();
        String slug = "m-" + master.toString().substring(0, 8);
        jdbc.update("INSERT INTO master_profiles (id, user_id, slug) VALUES (?, ?, ?)", master, user, slug);
        jdbc.update("INSERT INTO master_slugs (slug, master_id, source) VALUES (?, ?, 'random')", slug, master);
        jdbc.update("INSERT INTO clients (id, master_id, name) VALUES (?, ?, 'Aysel')", client, master);
        return new Fixture(user, master, client, slug);
    }

    private List<String> columns(String table) {
        return jdbc.queryForList("SELECT column_name FROM information_schema.columns WHERE table_name = ?", String.class, table);
    }

    private String columnDefault(String table, String column) {
        return jdbc.queryForObject("SELECT column_default FROM information_schema.columns WHERE table_name = ? AND column_name = ?",
                String.class, table, column);
    }

    private record Fixture(UUID user, UUID master, UUID client, String slug) {
        String bind(String sql) {
            return sql.replace(":user", "'" + user + "'").replace(":master", "'" + master + "'")
                    .replace(":client", "'" + client + "'");
        }
    }
}
