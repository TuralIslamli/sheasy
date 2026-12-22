package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.test.system.CapturedOutput;

/** SUP-T6 {@code clear-phone} (specs/support-tools.md §3.4), AC T6-1…T6-7. */
class ClearPhoneSupportTest extends SupportPortTestBase {

    static final String PHONE = "+994501234567";
    static final String OTHER = "+994557654321";

    private static String path(Object user) {
        return "/internal/support/v1/accounts/" + user + "/clear-contact-phone";
    }

    private static String body(String phone, boolean confirm) {
        return "{\"phone\":\"" + phone + "\",\"confirm\":" + confirm + "}";
    }

    private UUID masterWithPhone() {
        UUID user = createMaster();
        jdbc.update("UPDATE businesses SET contact_phone = ? WHERE id = ?", PHONE, business(user));
        return user;
    }

    private UUID business(UUID user) {
        return jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ?", UUID.class, user);
    }

    private Map<String, Object> row(UUID user) {
        return jdbc.queryForMap("SELECT contact_phone, booking_enabled, updated_at FROM businesses WHERE id = ?",
                business(user));
    }

    private java.util.List<String> outcomes(UUID user) {
        return jdbc.queryForList("SELECT outcome FROM support_actions WHERE user_id = ? AND action = 'clear_phone' "
                + "ORDER BY at", String.class, user);
    }

    /** T6-1: no audit row for a bad body (§5.3 rule 4). */
    @ParameterizedTest
    @ValueSource(strings = {"0501234567", "+994 50 123 45 67", "+9945012345678", "+99450123456", "", "+995501234567"})
    void badPhoneIsInvalid(String phone) {
        UUID user = masterWithPhone();

        Http response = support(path(user), body(phone, true));

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        assertThat(response.fields()).containsExactly(Map.entry("phone", "invalid"));
        assertThat(row(user)).containsEntry("contact_phone", PHONE);
        assertThat(auditRows(user)).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"{}", "{\"phone\":null,\"confirm\":true}"})
    void missingPhoneIsRequired(String body) {
        UUID user = masterWithPhone();

        Http response = support(path(user), body);

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsExactly(Map.entry("phone", "required"));
        assertThat(auditRows(user)).isZero();
    }

    @Test
    void userIdThatIsNotAUuidV4IsValidationError() {
        Http response = support(path("not-a-uuid"), body(PHONE, true));

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).containsOnlyKeys("userId");
    }

    @Test
    void unknownUserIsNotFound() {
        UUID unknown = UUID.randomUUID();

        Http response = support(path(unknown), body(PHONE, true));

        assertThat(response.status()).isEqualTo(404);
        assertThat(response.code()).isEqualTo("NOT_FOUND");
        assertThat(outcomes(unknown)).containsExactly("NOT_FOUND");
    }

    /** T6-2 and T6-7 (refusal). */
    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void otherPhoneIsMismatch(boolean confirm, CapturedOutput output) {
        UUID user = masterWithPhone();
        Map<String, Object> before = row(user);

        Http response = support(path(user), body(OTHER, confirm));

        assertThat(response.status()).isEqualTo(409);
        assertThat(response.code()).isEqualTo("PHONE_MISMATCH");
        assertThat(response.body()).doesNotContain(PHONE).doesNotContain(OTHER);
        assertThat(output.getAll()).doesNotContain(PHONE).doesNotContain(OTHER);
        assertThat(row(user)).isEqualTo(before);
        assertThat(outcomes(user)).containsExactly("PHONE_MISMATCH");
    }

    /** T6-3. */
    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void noPhoneOrNoBusiness(boolean confirm) {
        for (UUID user : new UUID[] {createMaster(), createUser()}) {
            Http response = support(path(user), body(PHONE, confirm));

            assertThat(response.status()).isEqualTo(409);
            assertThat(response.code()).isEqualTo("NO_CONTACT_PHONE");
            assertThat(outcomes(user)).containsExactly("NO_CONTACT_PHONE");
        }
    }

    /** T6-4 and T6-7. */
    @Test
    void previewShowsMaskedPhoneAndChangesNothing(CapturedOutput output) {
        UUID user = masterWithPhone();
        Map<String, Object> before = row(user);

        Http response = support(path(user), "{\"phone\":\"" + PHONE + "\"}");

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("preview").asBoolean()).isTrue();
        assertThat(response.json().path("userId").asText()).isEqualTo(user.toString());
        assertThat(response.json().path("businessId").asText()).isEqualTo(business(user).toString());
        assertThat(response.json().path("contactPhoneMasked").asText()).isEqualTo("+99450***4567");
        assertThat(response.json().path("bookingEnabled").asBoolean()).isTrue();
        assertThat(response.body()).doesNotContain(PHONE);
        assertThat(output.getAll()).doesNotContain(PHONE);
        assertThat(row(user)).isEqualTo(before);
        assertThat(outcomes(user)).containsExactly("preview");
    }

    /** T6-5 and T6-7. */
    @Test
    void confirmClearsPhoneAndBookingBecomesUnavailable(CapturedOutput output) {
        UUID user = masterWithPhone();
        UUID business = business(user);
        jdbc.update("UPDATE businesses SET display_name = 'Aynur' WHERE id = ?", business);
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount) VALUES (?, ?, 'Manikur', 60, 20)",
                UUID.randomUUID(), business);
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, 1, '09:00', '18:00')",
                business);
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);
        assertThat(publicMaster(slug).json().path("bookingAvailable").asBoolean()).isTrue();

        Http response = support(path(user), body(PHONE, true));

        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("preview").asBoolean()).isFalse();
        assertThat(response.json().path("businessId").asText()).isEqualTo(business.toString());
        assertThat(response.json().path("bookingAvailable").asBoolean()).isFalse();
        assertThat(row(user)).containsEntry("contact_phone", null).containsEntry("booking_enabled", true);
        assertThat(publicMaster(slug).json().path("bookingAvailable").asBoolean()).isFalse();
        assertThat(outcomes(user)).containsExactly("ok");
        assertThat(response.body()).doesNotContain(PHONE);
        assertThat(output.getAll()).doesNotContain(PHONE)
                .contains("support_action action=clear_phone actor=tural ticket=2027-001 userId=" + user + " outcome=ok");
    }

    /** QA (Idrak): a repeated confirm (a second paste of the same command) changes nothing and says why. */
    @Test
    void secondConfirmIsNoContactPhone() {
        UUID user = masterWithPhone();
        assertThat(support(path(user), body(PHONE, true)).status()).isEqualTo(200);
        Object updatedAt = row(user).get("updated_at");

        Http again = support(path(user), body(PHONE, true));

        assertThat(again.status()).isEqualTo(409);
        assertThat(again.code()).isEqualTo("NO_CONTACT_PHONE");
        assertThat(row(user)).containsEntry("contact_phone", null).containsEntry("updated_at", updatedAt);
        assertThat(outcomes(user)).containsExactly("ok", "NO_CONTACT_PHONE");
    }

    private Http publicMaster(String slug) {
        return raw(apiPort, "GET", "/v1/public/masters/" + slug, Map.of("Host", "127.0.0.1:" + apiPort), null);
    }

    /** T6-6. */
    @Test
    void phoneChangedAfterPreviewIsMismatch() {
        UUID user = masterWithPhone();
        assertThat(support(path(user), body(PHONE, false)).status()).isEqualTo(200);
        jdbc.update("UPDATE businesses SET contact_phone = ? WHERE id = ?", OTHER, business(user));

        Http response = support(path(user), body(PHONE, true));

        assertThat(response.status()).isEqualTo(409);
        assertThat(response.code()).isEqualTo("PHONE_MISMATCH");
        assertThat(row(user)).containsEntry("contact_phone", OTHER);
        assertThat(outcomes(user)).containsExactly("preview", "PHONE_MISMATCH");
    }

    /** §3.4 rule 6: the phone changes between the check and the UPDATE (the master's transaction holds the row). */
    @Test
    void phoneChangedDuringConfirmIsMismatch() {
        UUID user = masterWithPhone();
        UUID business = business(user);

        CompletableFuture<Http> response = transactions.execute(status -> {
            jdbc.update("UPDATE businesses SET contact_phone = ? WHERE id = ?", OTHER, business);
            CompletableFuture<Http> pending = CompletableFuture.supplyAsync(() -> support(path(user), body(PHONE, true)));
            awaitBlockedUpdate();
            return pending;
        });

        Http result = response.orTimeout(15, TimeUnit.SECONDS).join();
        assertThat(result.status()).isEqualTo(409);
        assertThat(result.code()).isEqualTo("PHONE_MISMATCH");
        assertThat(row(user)).containsEntry("contact_phone", OTHER);
        assertThat(outcomes(user)).containsExactly("PHONE_MISMATCH");
    }

    private void awaitBlockedUpdate() {
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(10);
        // pg_locks is read live (pg_stat_activity is frozen for the length of this transaction).
        while (jdbc.queryForObject("SELECT count(*) FROM pg_locks WHERE NOT granted", Integer.class) == 0) {
            assertThat(System.nanoTime()).as("the support UPDATE waits for the row lock").isLessThan(deadline);
            Thread.onSpinWait();
        }
    }
}
