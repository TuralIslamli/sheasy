package app.sheasy.schema;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import app.sheasy.support.IntegrationTest;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.MethodSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * V1 baseline = specs/data-models.md §1–§13 (PROFILE-06): 15 tables, business ownership (D-59), no passwords and no
 * master phone in {@code users} (D-56), constraint names prefixed with the table name.
 */
class SchemaMigrationTest extends IntegrationTest {

    /** data-models §16 row 9. */
    private static final List<String> R1_TABLES = List.of("users", "auth_identities", "businesses", "business_members",
            "business_slugs", "working_days", "working_breaks", "days_off", "services", "clients", "appointments",
            "online_bookings", "devices", "business_entitlements", "domain_events", "email_change_log", "support_actions",
            "special_days", "special_day_breaks");

    private static final String APPOINTMENT = "INSERT INTO appointments (id, business_id, client_id, service_name, "
            + "duration_minutes, starts_at, ends_at, source) VALUES (gen_random_uuid(), :business, :client, 'X', 30, ";

    @Autowired
    TransactionTemplate tx;

    @Test
    void createsExactlyTheR1Tables() {
        List<String> tables = jdbc.queryForList(
                "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' "
                        + "AND table_type = 'BASE TABLE' AND table_name <> 'flyway_schema_history'", String.class);
        assertThat(tables).containsExactlyInAnyOrderElementsOf(R1_TABLES);
    }

    @Test
    void noMasterOrPhoneNumberInTableOrColumnNamesExceptClientPhone() {
        List<String> offending = jdbc.queryForList(
                "SELECT table_name || '.' || column_name FROM information_schema.columns WHERE table_schema = 'public' "
                        + "AND table_name <> 'flyway_schema_history' "
                        + "AND (table_name LIKE '%master%' OR column_name LIKE '%master%' OR column_name LIKE '%phone_number%')",
                String.class);
        assertThat(offending).containsExactly("clients.phone_number");
    }

    @Test
    void usersHaveEmailTokensValidAfterAndTermsButNoPasswordOrPhone() {
        assertThat(columns("users")).contains("email", "email_verified_at", "email_is_private_relay", "tokens_valid_after",
                        "last_login_at", "terms_accepted_at", "terms_version", "privacy_policy_version", "locale", "status")
                .doesNotContain("password_hash", "password_changed_at", "phone_number", "subscription_tier");
        UUID id = createUser();
        assertThat(jdbc.queryForMap("SELECT locale, status, email_is_private_relay FROM users WHERE id = ?", id))
                .containsEntry("locale", "az").containsEntry("status", "active").containsEntry("email_is_private_relay", false);
    }

    @Test
    void businessesHaveNoUserAndDefaultToBakuFreeAndBookingOn() {
        assertThat(columns("businesses")).contains("contact_phone", "subscription_tier").doesNotContain("user_id");
        UUID business = createBusiness(createUser());
        assertThat(jdbc.queryForMap("SELECT timezone, subscription_tier, booking_enabled, buffer_minutes, sectors::text AS sectors, "
                        + "display_name, contact_phone FROM businesses WHERE id = ?", business))
                .containsEntry("timezone", "Asia/Baku").containsEntry("subscription_tier", "free")
                .containsEntry("booking_enabled", true).containsEntry("buffer_minutes", 0)
                .containsEntry("sectors", "{}").containsEntry("display_name", null).containsEntry("contact_phone", null);
        assertThat(columnDefault("services", "currency")).contains("AZN");
        assertThat(columnDefault("appointments", "currency")).contains("AZN");
    }

    /** V4 (SUP-T5): nullable support block, not blocked by default. */
    @Test
    void businessesAreNotBlockedByDefault() {
        assertThat(jdbc.queryForMap("SELECT data_type, is_nullable, column_default FROM information_schema.columns "
                        + "WHERE table_schema = 'public' AND table_name = 'businesses' AND column_name = 'blocked_at'"))
                .containsEntry("data_type", "timestamp with time zone").containsEntry("is_nullable", "YES")
                .containsEntry("column_default", null);
        UUID business = createBusiness(createUser());
        assertThat(jdbc.queryForObject("SELECT blocked_at FROM businesses WHERE id = ?", Object.class, business)).isNull();
    }

    @Test
    void onlineBookingsStorePhoneHashOnlyAndIdentitiesStoreNoEmail() {
        assertThat(columns("online_bookings")).contains("client_phone_hash", "ip_hash", "device_hash")
                .doesNotContain("client_phone");
        assertThat(columns("auth_identities")).contains("provider_subject", "apple_refresh_token_enc").doesNotContain("email");
    }

    @Test
    void domainEventsDefaults() {
        UUID business = createBusiness(createUser());
        jdbc.update("INSERT INTO domain_events (id, business_id, event_type) VALUES (gen_random_uuid(), ?, 'slug.changed')", business);
        assertThat(jdbc.queryForMap("SELECT properties::text AS properties, schema_version, actor_user_id, entity_id "
                        + "FROM domain_events WHERE business_id = ?", business))
                .containsEntry("properties", "{}").containsEntry("schema_version", 1)
                .containsEntry("actor_user_id", null).containsEntry("entity_id", null);
    }

    @Test
    void createsSpecIndexes() {
        List<String> indexes = jdbc.queryForList("SELECT indexname FROM pg_indexes WHERE schemaname = 'public'", String.class);
        assertThat(indexes).contains("users_email_uq", "auth_identities_provider_subject_uq", "auth_identities_user_provider_uq",
                "businesses_slug_uq", "business_members_pk", "business_members_owner_uq", "business_members_user_idx",
                "business_slugs_business_created_idx", "business_slugs_manual_idx", "business_slugs_business_slug_uq", "working_breaks_business_weekday_start_idx",
                "days_off_business_end_date_idx", "services_business_name_uq", "services_business_created_idx",
                "clients_business_phone_uq", "clients_business_last_activity_idx", "appointments_business_starts_idx",
                "appointments_business_starts_active_idx", "appointments_client_starts_idx",
                "appointments_business_created_online_idx", "online_bookings_phone_created_idx",
                "online_bookings_business_phone_idx", "online_bookings_device_created_idx",
                "online_bookings_business_ip_created_idx", "online_bookings_business_created_idx",
                "devices_fcm_token_md5_uq", "devices_user_last_seen_idx", "business_entitlements_pk",
                "domain_events_business_occurred_idx", "domain_events_type_occurred_idx", "domain_events_actor_user_idx");
        assertThat(indexes).noneMatch(name -> name.contains("master"));
    }

    @Test
    void foreignKeyActionsMatchSpec() {
        Map<String, String> actions = new HashMap<>();
        jdbc.query("SELECT conname, confdeltype::text AS confdeltype FROM pg_constraint "
                        + "WHERE contype = 'f' AND connamespace = 'public'::regnamespace",
                (RowCallbackHandler) rs -> actions.put(rs.getString("conname"), rs.getString("confdeltype")));
        // c = CASCADE, n = SET NULL, a = NO ACTION
        assertThat(actions).containsEntry("auth_identities_user_fk", "c").containsEntry("business_members_business_fk", "c")
                .containsEntry("business_members_user_fk", "c").containsEntry("business_slugs_business_fk", "n")
                .containsEntry("businesses_slug_fk", "a").containsEntry("working_days_business_fk", "c")
                .containsEntry("working_breaks_day_fk", "c").containsEntry("days_off_business_fk", "c")
                .containsEntry("services_business_fk", "c").containsEntry("clients_business_fk", "c")
                .containsEntry("appointments_business_fk", "c").containsEntry("appointments_client_fk", "n")
                .containsEntry("appointments_service_fk", "n").containsEntry("online_bookings_appointment_fk", "c")
                .containsEntry("online_bookings_business_fk", "c").containsEntry("devices_user_fk", "c")
                .containsEntry("business_entitlements_business_fk", "c").containsEntry("domain_events_business_fk", "c")
                .containsEntry("domain_events_actor_user_fk", "n");
        assertThat(jdbc.queryForObject("SELECT condeferrable AND condeferred FROM pg_constraint WHERE conname = 'businesses_slug_fk'",
                Boolean.class)).isTrue();
        assertThat(jdbc.queryForObject("SELECT condeferrable AND condeferred FROM pg_constraint WHERE conname = 'business_slugs_business_fk'",
                Boolean.class)).isTrue();
        assertThat(actions.keySet()).allMatch(name -> R1_TABLES.stream().anyMatch(table -> name.startsWith(table + "_")));
    }

    static Stream<Arguments> violations() {
        return Stream.of(
                // users (D-56)
                Arguments.of("UPDATE users SET email = 'Aynur@gmail.com' WHERE id = :user", "users_email_ck"),
                Arguments.of("UPDATE users SET email = 'aynur@' WHERE id = :user", "users_email_ck"),
                Arguments.of("UPDATE users SET email = 'aynur@gmail' WHERE id = :user", "users_email_ck"),
                Arguments.of("UPDATE users SET email = (SELECT email FROM users WHERE id = :other) WHERE id = :user", "users_email_uq"),
                Arguments.of("UPDATE users SET locale = 'de' WHERE id = :user", "users_locale_ck"),
                Arguments.of("UPDATE users SET status = 'blocked' WHERE id = :user", "users_status_ck"),
                // auth_identities
                Arguments.of("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES "
                        + "(gen_random_uuid(), :user, 'google', 'same-sub'), (gen_random_uuid(), :other, 'google', 'same-sub')",
                        "auth_identities_provider_subject_uq"),
                Arguments.of("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES "
                        + "(gen_random_uuid(), :user, 'facebook', 'fb-sub')", "auth_identities_provider_ck"),
                Arguments.of("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES "
                        + "(gen_random_uuid(), :user, 'google', 'g-1'), (gen_random_uuid(), :user, 'google', 'g-2')",
                        "auth_identities_user_provider_uq"),
                // businesses
                Arguments.of("UPDATE businesses SET contact_phone = '+99450123456' WHERE id = :business", "businesses_contact_phone_ck"),
                Arguments.of("UPDATE businesses SET contact_phone = '0501234567' WHERE id = :business", "businesses_contact_phone_ck"),
                Arguments.of("UPDATE businesses SET sectors = '{manicure,manicure}' WHERE id = :business", "businesses_sectors_ck"),
                Arguments.of("UPDATE businesses SET sectors = '{unknown}' WHERE id = :business", "businesses_sectors_ck"),
                Arguments.of("UPDATE businesses SET sectors = '{yoga,yoga}' WHERE id = :business", "businesses_sectors_ck"),
                Arguments.of("UPDATE businesses SET sectors = '{trainer}' WHERE id = :business", "businesses_sectors_ck"),
                Arguments.of("UPDATE businesses SET timezone = 'Europe/Moscow' WHERE id = :business", "businesses_timezone_ck"),
                Arguments.of("UPDATE businesses SET buffer_minutes = 7 WHERE id = :business", "businesses_buffer_minutes_ck"),
                Arguments.of("UPDATE businesses SET display_name = 'A' WHERE id = :business", "businesses_display_name_ck"),
                Arguments.of("UPDATE businesses SET subscription_tier = 'gold' WHERE id = :business", "businesses_subscription_tier_ck"),
                // business_members (D-59)
                Arguments.of("INSERT INTO business_members (business_id, user_id, role) VALUES (:business, :other, 'owner')",
                        "business_members_owner_uq"),
                Arguments.of("INSERT INTO business_members (business_id, user_id, role) VALUES (:business, :other, 'manager')",
                        "business_members_role_ck"),
                Arguments.of("INSERT INTO business_members (business_id, user_id, role) VALUES (:business, :user, 'staff')",
                        "business_members_pk"),
                // business_slugs
                Arguments.of("INSERT INTO business_slugs (slug, source) VALUES ('ab--cd', 'manual')", "business_slugs_slug_ck"),
                Arguments.of("INSERT INTO business_slugs (slug, source) VALUES ('-abc', 'manual')", "business_slugs_slug_ck"),
                Arguments.of("INSERT INTO business_slugs (slug, source) VALUES ('Abc', 'manual')", "business_slugs_slug_ck"),
                Arguments.of("INSERT INTO business_slugs (slug, source) VALUES ('abc', 'import')", "business_slugs_source_ck"),
                // schedule
                Arguments.of("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (:business, 8, '09:00', '18:00')",
                        "working_days_weekday_ck"),
                Arguments.of("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (:business, 2, '09:10', '18:00')",
                        "working_days_start_grid_ck"),
                Arguments.of("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (:business, 2, '18:00', '09:00')",
                        "working_days_period_ck"),
                Arguments.of("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (:business, 2, '09:00', '24:00')",
                        "working_days_period_ck"),
                Arguments.of("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) "
                        + "VALUES (gen_random_uuid(), :business, 3, '12:00', '13:00')", "working_breaks_day_fk"),
                Arguments.of("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (gen_random_uuid(), :business, '2027-01-02', '2027-01-01')",
                        "days_off_range_ck"),
                Arguments.of("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (gen_random_uuid(), :business, '2027-01-01', '2028-01-05')",
                        "days_off_range_ck"),
                Arguments.of("INSERT INTO special_days (business_id, local_date, start_time, end_time) VALUES (:business, '2027-01-02', '09:00', '18:10')",
                        "special_days_grid"),
                Arguments.of("INSERT INTO special_days (business_id, local_date, start_time, end_time) VALUES (:business, '2027-01-02', '18:00', '09:00')",
                        "special_days_order"),
                Arguments.of("INSERT INTO special_day_breaks (id, business_id, local_date, start_time, end_time) "
                        + "VALUES (gen_random_uuid(), :business, '2027-01-02', '12:00', '13:00')", "special_day_breaks_day"),
                // services, clients, appointments
                Arguments.of("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, currency) "
                        + "VALUES (gen_random_uuid(), :business, 'X', 30, 10, 'USD')", "services_currency_ck"),
                Arguments.of("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) "
                        + "VALUES (gen_random_uuid(), :business, 'X', 10, 10)", "services_duration_ck"),
                Arguments.of("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) "
                        + "VALUES (gen_random_uuid(), :business, 'X', 30, 10001)", "services_price_ck"),
                Arguments.of("INSERT INTO clients (id, business_id, name) VALUES (gen_random_uuid(), :business, 'A')", "clients_name_ck"),
                Arguments.of("INSERT INTO clients (id, business_id, name, phone_number) VALUES (gen_random_uuid(), :business, 'Aysel', '0501234567')",
                        "clients_phone_number_ck"),
                Arguments.of(APPOINTMENT + "'2026-12-01T10:00:00Z', '2026-12-01T10:45:00Z', 'manual')", "appointments_ends_at_ck"),
                Arguments.of(APPOINTMENT + "'2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'phone')", "appointments_source_ck"),
                Arguments.of("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, source, status) "
                        + "VALUES (gen_random_uuid(), :business, :client, 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual', 'done')",
                        "appointments_status_ck"),
                Arguments.of("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (gen_random_uuid(), :user, 'token-token-token-token', 'web')",
                        "devices_platform_ck"),
                // business_entitlements, domain_events (D-59)
                Arguments.of("INSERT INTO business_entitlements (business_id, feature_key, source) VALUES (:business, 'Seats', 'grant')",
                        "business_entitlements_feature_key_ck"),
                Arguments.of("INSERT INTO business_entitlements (business_id, feature_key, source) VALUES (:business, 'seats', 'promo')",
                        "business_entitlements_source_ck"),
                Arguments.of("INSERT INTO domain_events (id, business_id, event_type) VALUES (gen_random_uuid(), :business, 'Booking-Created')",
                        "domain_events_event_type_ck"),
                Arguments.of("INSERT INTO domain_events (id, business_id, event_type) VALUES (gen_random_uuid(), :business, 'booking')",
                        "domain_events_event_type_ck"));
    }

    /** Each statement runs after a valid fixture and must be rejected by the named CHECK / FK / UNIQUE. */
    @ParameterizedTest(name = "{1}: {0}")
    @MethodSource("violations")
    void rejectsRowsViolatingSpecConstraints(String statement, String constraint) {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture fixture = fixture();
            jdbc.update(fixture.bind(statement));
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class);
        assertThat(violatedConstraint(error)).isEqualTo(constraint);
    }

    /** FB-09 (V3): all 13 sectors, including fitness, yoga, pilates, fit the CHECK. */
    @Test
    void acceptsAllThirteenSectors() {
        tx.executeWithoutResult(status -> {
            Fixture fixture = fixture();
            assertThat(jdbc.update(fixture.bind("UPDATE businesses SET sectors = '{manicure,hair_cut,hair_color,eyelash,cosmetology,"
                    + "massage,makeup,barber,tattoo,fitness,yoga,pilates,other}' WHERE id = :business"))).isEqualTo(1);
            status.setRollbackOnly();
        });
    }

    /** CLIENT-01 review F-3: the composite FK (business_id, client_id) rejects a client of another business in the database. */
    @Test
    void rejectsAnAppointmentWithAClientOfAnotherBusiness() {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture mine = fixture();
            Fixture foreign = fixture();
            jdbc.update(mine.bind(APPOINTMENT.replace(":client", "'" + foreign.client() + "'")
                    + "'2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')"));
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class);
        assertThat(violatedConstraint(error)).isEqualTo("appointments_client_fk");
    }

    /** APPT-01 review F-1: the composite FK rejects a service of another business in the database. */
    @Test
    void rejectsAnAppointmentWithAServiceOfAnotherBusiness() {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture mine = fixture();
            Fixture foreign = fixture();
            UUID service = UUID.randomUUID();
            jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, 'X', 30, 10)",
                    service, foreign.business());
            jdbc.update(mine.bind("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, "
                    + "starts_at, ends_at, source) VALUES (gen_random_uuid(), :business, :client, '" + service
                    + "', 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')"));
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class);
        assertThat(violatedConstraint(error)).isEqualTo("appointments_service_fk");
    }

    /** PROFILE-02, tenant FK rule: the composite businesses_slug_fk refuses a current slug owned by another business. */
    @Test
    void rejectsABusinessWhoseCurrentSlugBelongsToAnotherBusiness() {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture mine = fixture();
            Fixture foreign = fixture();
            String historical = "hist-" + foreign.business().toString().substring(0, 8);
            jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", historical, foreign.business());
            jdbc.execute("SET CONSTRAINTS businesses_slug_fk IMMEDIATE"); // checked now, not at commit
            jdbc.update("UPDATE businesses SET slug = ? WHERE id = ?", historical, mine.business());
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class);
        assertThat(violatedConstraint(error)).isEqualTo("businesses_slug_fk");
    }

    /** The composite FK also refuses a slug that is reserved but not yet assigned ({@code business_id IS NULL}). */
    @Test
    void rejectsABusinessWhoseCurrentSlugIsUnassigned() {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture mine = fixture();
            String unassigned = "free-" + mine.business().toString().substring(0, 8);
            jdbc.update("INSERT INTO business_slugs (slug, source) VALUES (?, 'random')", unassigned);
            jdbc.execute("SET CONSTRAINTS businesses_slug_fk IMMEDIATE"); // checked now, not at commit
            jdbc.update("UPDATE businesses SET slug = ? WHERE id = ?", unassigned, mine.business());
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class);
        assertThat(violatedConstraint(error)).isEqualTo("businesses_slug_fk");
    }

    /** Leyla PROFILE-02 F-4: the slug of a deleted account cannot be handed to another business. */
    @Test
    void slugOfADeletedAccountCannotBeReassigned() {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture gone = fixture();
            Fixture other = fixture();
            jdbc.update("DELETE FROM businesses WHERE id = ?", gone.business());
            jdbc.update("UPDATE business_slugs SET business_id = ? WHERE slug = ?", other.business(), gone.slug());
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("business_slugs_guard");
    }

    /** F-4 re-review: a slug row cannot be deleted (delete + insert would re-assign it), owned or reserved after deletion. */
    @Test
    void slugRowsCannotBeDeleted() {
        for (boolean accountDeleted : new boolean[] {false, true}) {
            Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
                Fixture f = fixture();
                if (accountDeleted) {
                    jdbc.update("DELETE FROM businesses WHERE id = ?", f.business());
                }
                jdbc.update("DELETE FROM business_slugs WHERE slug = ?", f.slug());
            }));
            assertThat(error).as("account deleted: %s", accountDeleted).isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("business_slugs_no_delete");
        }
    }

    /** Account deletion still works with both slug triggers: business_id becomes NULL, the row stays (committed). */
    @Test
    void deletingABusinessKeepsItsSlugRowsWithoutOwner() {
        UUID business = createBusiness(createUser());
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", "hist-" + slug, business);

        assertThat(jdbc.update("DELETE FROM businesses WHERE id = ?", business)).isEqualTo(1);

        assertThat(jdbc.queryForList("SELECT business_id FROM business_slugs WHERE slug IN (?, ?)", slug, "hist-" + slug))
                .hasSize(2).allSatisfy(row -> assertThat(row.get("business_id")).isNull());
    }

    /** F-4: a slug row of a living business is not moved to another business and its slug is not renamed. */
    @ParameterizedTest
    @ValueSource(strings = {"UPDATE business_slugs SET business_id = :other_business WHERE slug = :slug",
            "UPDATE business_slugs SET slug = 'renamed-' || substr(md5(random()::text), 1, 8) WHERE slug = :slug"})
    void slugRowsAreNeverReassigned(String sql) {
        Throwable error = catchThrowable(() -> tx.executeWithoutResult(status -> {
            Fixture mine = fixture();
            Fixture other = fixture();
            jdbc.update(sql.replace(":other_business", "'" + other.business() + "'").replace(":slug", "'" + mine.slug() + "'"));
        }));
        assertThat(error).isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("business_slugs_guard");
    }

    /** Hard delete of a service clears only {@code service_id}; {@code business_id} is NOT NULL and must stay. */
    @Test
    void deletingAServiceClearsOnlyTheServiceIdOfItsAppointments() {
        tx.executeWithoutResult(status -> {
            Fixture f = fixture();
            UUID service = UUID.randomUUID();
            UUID appointment = UUID.randomUUID();
            jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, 'X', 30, 10)",
                    service, f.business());
            jdbc.update(f.bind("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, "
                    + "starts_at, ends_at, source) VALUES ('" + appointment + "', :business, :client, '" + service
                    + "', 'X', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')"));

            jdbc.update("DELETE FROM services WHERE id = ?", service);

            assertThat(jdbc.queryForObject("SELECT service_id IS NULL AND business_id = ? FROM appointments WHERE id = ?", Boolean.class,
                    f.business(), appointment)).isTrue();
            status.setRollbackOnly();
        });
    }

    /** CLIENT-02 S21: even a direct delete keeps the appointments, and only {@code client_id} becomes NULL. */
    @Test
    void deletingAClientClearsOnlyTheClientIdOfItsAppointments() {
        tx.executeWithoutResult(status -> {
            Fixture f = fixture();
            jdbc.update(f.bind(APPOINTMENT + "'2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')"));

            jdbc.update("DELETE FROM clients WHERE id = ?", f.client());

            assertThat(jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ? AND client_id IS NULL", Integer.class,
                    f.business())).isEqualTo(1);
            status.setRollbackOnly();
        });
    }

    @Test
    void acceptsValidRows() {
        tx.executeWithoutResult(status -> {
            Fixture f = fixture();
            jdbc.update(f.bind("UPDATE businesses SET contact_phone = NULL WHERE id = :business"));
            jdbc.update(f.bind("UPDATE businesses SET contact_phone = '+994121234567', sectors = '{manicure,barber}', "
                    + "display_name = 'Aynur Studio', subscription_tier = 'pro' WHERE id = :business"));
            jdbc.update(f.bind("UPDATE users SET email = 'aynur.k+1@mail.example.az', email_is_private_relay = true WHERE id = :user"));
            jdbc.update(f.bind("INSERT INTO auth_identities (id, user_id, provider, provider_subject, apple_refresh_token_enc) VALUES "
                    + "(gen_random_uuid(), :user, 'apple', 'apple-sub', 'bm9uY2U='), (gen_random_uuid(), :user, 'google', 'google-sub', NULL)"));
            jdbc.update(f.bind("INSERT INTO business_members (business_id, user_id, role) VALUES (:business, :other, 'staff')"));
            jdbc.update(f.bind("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (:business, 1, '09:00', '18:00')"));
            jdbc.update(f.bind("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (gen_random_uuid(), :business, 1, '13:00', '14:00')"));
            jdbc.update(f.bind(APPOINTMENT + "'2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'manual')"));
            jdbc.update(f.bind("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (gen_random_uuid(), :user, repeat('a', 4096), 'ios')"));
            jdbc.update(f.bind("INSERT INTO business_entitlements (business_id, feature_key, limit_value, source, valid_until) "
                    + "VALUES (:business, 'analytics.finance', 5, 'trial', now() + interval '7 days')"));
            jdbc.update(f.bind("INSERT INTO domain_events (id, business_id, actor_user_id, event_type, entity_id, properties) "
                    + "VALUES (gen_random_uuid(), :business, :user, 'appointment.status_changed', gen_random_uuid(), "
                    + "'{\"from\":\"scheduled\",\"to\":\"completed\",\"source\":\"manual\"}')"));
            status.setRollbackOnly();
        });
    }

    @Test
    void businessDeletionCascadesAndKeepsSlugReserved() {
        tx.executeWithoutResult(status -> {
            Fixture f = fullFixture();
            jdbc.update("DELETE FROM businesses WHERE id = ?", f.business);

            for (String table : List.of("working_days", "working_breaks", "days_off", "special_days", "special_day_breaks",
                    "services", "clients", "appointments",
                    "online_bookings", "business_members", "business_entitlements", "domain_events")) {
                assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE business_id = ?", Integer.class, f.business))
                        .as(table).isZero();
            }
            assertThat(jdbc.queryForObject("SELECT count(*) FROM business_slugs WHERE slug = ? AND business_id IS NULL",
                    Integer.class, f.slug)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE id = ?", Integer.class, f.user)).isEqualTo(1);
            status.setRollbackOnly();
        });
    }

    @Test
    void userDeletionRemovesIdentitiesDevicesMembershipAndKeepsEventsAnonymous() {
        tx.executeWithoutResult(status -> {
            Fixture f = fullFixture();
            jdbc.update("DELETE FROM users WHERE id = ?", f.user);

            for (String table : List.of("auth_identities", "devices", "business_members")) {
                assertThat(jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE user_id = ?", Integer.class, f.user))
                        .as(table).isZero();
            }
            assertThat(jdbc.queryForObject("SELECT count(*) FROM businesses WHERE id = ?", Integer.class, f.business)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND actor_user_id IS NULL",
                    Integer.class, f.business)).isEqualTo(1);
            status.setRollbackOnly();
        });
    }

    /** User + business (slug, owner membership) + client + a second user without a business. */
    private Fixture fixture() {
        UUID user = createUser();
        UUID other = createUser();
        UUID business = createBusiness(user);
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Aysel')", client, business);
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
        return new Fixture(user, other, business, client, slug);
    }

    /** {@link #fixture()} plus one row in every table that belongs to the business or to the user. */
    private Fixture fullFixture() {
        Fixture f = fixture();
        jdbc.update(f.bind("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (:business, 1, '09:00', '18:00')"));
        jdbc.update(f.bind("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (gen_random_uuid(), :business, 1, '13:00', '14:00')"));
        jdbc.update(f.bind("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (gen_random_uuid(), :business, '2027-01-01', '2027-01-05')"));
        jdbc.update(f.bind("INSERT INTO special_days (business_id, local_date, start_time, end_time) VALUES (:business, '2027-01-06', '09:00', '18:00')"));
        jdbc.update(f.bind("INSERT INTO special_day_breaks (id, business_id, local_date, start_time, end_time) VALUES (gen_random_uuid(), :business, '2027-01-06', '13:00', '14:00')"));
        UUID service = UUID.randomUUID();
        jdbc.update(f.bind("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES ('" + service
                + "', :business, 'Manicure', 30, 20)"));
        UUID appointment = UUID.randomUUID();
        jdbc.update(f.bind("INSERT INTO appointments (id, business_id, client_id, service_id, service_name, duration_minutes, "
                + "starts_at, ends_at, source) VALUES ('" + appointment + "', :business, :client, '" + service
                + "', 'Manicure', 30, '2026-12-01T10:00:00Z', '2026-12-01T10:30:00Z', 'online')"));
        jdbc.update(f.bind("INSERT INTO online_bookings (appointment_id, business_id, client_phone_hash, locale, consent_accepted_at, "
                + "privacy_policy_version) VALUES ('" + appointment + "', :business, repeat('a', 64), 'az', now(), '2026-12-01')"));
        jdbc.update(f.bind("INSERT INTO business_entitlements (business_id, feature_key, source) VALUES (:business, 'seats', 'grant')"));
        jdbc.update(f.bind("INSERT INTO domain_events (id, business_id, actor_user_id, event_type) "
                + "VALUES (gen_random_uuid(), :business, :user, 'onboarding.completed')"));
        jdbc.update(f.bind("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (gen_random_uuid(), :user, 'google', 'g-' || :user)"));
        jdbc.update(f.bind("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES (gen_random_uuid(), :user, 'fcm-' || :user, 'android')"));
        return f;
    }

    private static final Pattern CONSTRAINT = Pattern.compile("constraint \"([a-z0-9_]+)\"");

    /**
     * Name of the constraint (or unique index) from the PostgreSQL primary message, e.g. {@code violates check constraint
     * "users_email_ck"}; the row detail is not in the message (logServerErrorDetail=false).
     */
    private static String violatedConstraint(Throwable error) {
        for (Throwable cause = error; cause != null; cause = cause.getCause()) {
            Matcher matcher = CONSTRAINT.matcher(String.valueOf(cause.getMessage()));
            if (matcher.find()) {
                return matcher.group(1);
            }
        }
        return null;
    }

    private List<String> columns(String table) {
        return jdbc.queryForList("SELECT column_name FROM information_schema.columns WHERE table_schema = 'public' AND table_name = ?",
                String.class, table);
    }

    private String columnDefault(String table, String column) {
        return jdbc.queryForObject("SELECT column_default FROM information_schema.columns WHERE table_schema = 'public' "
                + "AND table_name = ? AND column_name = ?", String.class, table, column);
    }

    private record Fixture(UUID user, UUID other, UUID business, UUID client, String slug) {
        String bind(String sql) {
            return sql.replace(":user", "'" + user + "'").replace(":other", "'" + other + "'")
                    .replace(":business", "'" + business + "'").replace(":client", "'" + client + "'");
        }
    }
}
