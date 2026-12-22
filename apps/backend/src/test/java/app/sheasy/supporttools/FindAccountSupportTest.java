package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.common.crypto.PiiHasher;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import tools.jackson.databind.JsonNode;

/** SUP-T1 {@code find} (specs/support-tools.md §3.1), AC T1-V1…V3, T1-C1…C9, T1-S1, T1-S2. */
class FindAccountSupportTest extends SupportPortTestBase {

    private static final String SEARCH = "/internal/support/v1/accounts/search";

    @Autowired
    PiiHasher hasher;

    /** A fresh local part: the database is shared between tests. */
    private static String unique() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }

    private static String phone() {
        return "+99450" + String.format("%03d", (int) (Math.random() * 1000)) + "4567";
    }

    private Instant now() {
        return clock.instant().truncatedTo(ChronoUnit.SECONDS);
    }

    private void setEmail(UUID user, String email) {
        jdbc.update("UPDATE users SET email = ? WHERE id = ?", email, user);
    }

    private void logChange(UUID user, String oldEmail, String newEmail, Instant at) {
        jdbc.update("INSERT INTO email_change_log (id, user_id, changed_at, old_email_hash, new_email_hash) "
                + "VALUES (?, ?, ?, ?, ?)", UUID.randomUUID(), user, Timestamp.from(at), hasher.hashEmail(oldEmail),
                hasher.hashEmail(newEmail));
    }

    private UUID business(UUID user) {
        return jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ?", UUID.class, user);
    }

    private String slug(UUID user) {
        return jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business(user));
    }

    private Http search(String body) {
        return support(SEARCH, body);
    }

    private Http byEmail(String email) {
        return search("{\"mode\":\"email\",\"email\":\"" + email + "\"}");
    }

    private Http bySlug(String slug) {
        return search("{\"mode\":\"slug\",\"slug\":\"" + slug + "\"}");
    }

    private Http masked(String firstChar, String domain, Instant from, Instant to) {
        return search("{\"mode\":\"masked\",\"firstChar\":\"" + firstChar + "\",\"domain\":\"" + domain
                + "\",\"changedFrom\":\"" + from + "\",\"changedTo\":\"" + to + "\"}");
    }

    private static List<String> userIds(Http response) {
        List<String> ids = new ArrayList<>();
        response.json().path("results").forEach(r -> ids.add(r.path("userId").asText()));
        return ids;
    }

    private static JsonNode only(Http response) {
        assertThat(response.status()).isEqualTo(200);
        assertThat(response.json().path("results").size()).isEqualTo(1);
        return response.json().path("results").get(0);
    }

    /** T1-V1. */
    @ParameterizedTest
    @ValueSource(strings = {"{}", "{\"email\":\"a@x.az\"}", "{\"mode\":\"name\"}", "{\"mode\":1}", "{\"mode\":\"email\"}",
            "{\"mode\":\"masked\",\"firstChar\":\"a\",\"domain\":\"x.az\"}",
            "{\"mode\":\"email\",\"email\":\"a@x.az\",\"phone\":\"+994501234567\"}",
            "{\"mode\":\"email\",\"email\":\"not-an-email\"}", "{\"mode\":\"slug\",\"slug\":\"a_b\"}",
            "{\"mode\":\"masked\",\"firstChar\":\"a\",\"domain\":\"x.az\",\"changedFrom\":\"yesterday\"}"})
    void badRequestIsValidationErrorWithoutAudit(String body) {
        int before = allAuditRows();

        Http response = search(body);

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        assertThat(allAuditRows()).isEqualTo(before);
    }

    /** T1-V2. */
    @ParameterizedTest
    @ValueSource(strings = {"0501234567", "+994 50 123 45 67"})
    void phoneMustBeE164(String phone) {
        Http response = search("{\"mode\":\"phone\",\"phone\":\"" + phone + "\"}");

        assertThat(response.status()).isEqualTo(400);
        assertThat(response.fields()).isEqualTo(Map.of("phone", "invalid"));
    }

    /** T1-V3, plus the «not in the future» bound of §3.1. */
    @Test
    void windowMustBeOrderedShortAndNotInTheFuture() {
        Instant now = now();
        List<Http> responses = List.of(
                masked("a", "x.az", now.minus(Duration.ofHours(49)), now),
                masked("a", "x.az", now, now),
                masked("a", "x.az", now, now.minusSeconds(60)),
                masked("a", "x.az", now, now.plus(Duration.ofMinutes(6))));

        for (Http response : responses) {
            assertThat(response.status()).isEqualTo(400);
            assertThat(response.fields()).isEqualTo(Map.of("changedTo", "invalid"));
        }
        assertThat(masked("a", "x.az", now.minus(Duration.ofHours(48)), now).status()).isEqualTo(200);
    }

    /** T1-C1. */
    @Test
    void currentEmailIsFoundAfterNormalization(CapturedOutput output) {
        UUID user = createUser();
        String email = "aynur" + unique() + "@gmail.com";
        setEmail(user, email);

        JsonNode found = only(byEmail(" A" + email.substring(1).replace("gmail", "Gmail") + " "));

        assertThat(found.path("userId").asText()).isEqualTo(user.toString());
        assertThat(found.path("matchedBy").asText()).isEqualTo("current_email");
        assertThat(found.path("emailMasked").asText()).isEqualTo("a***@gmail.com");
        assertThat(found.path("createdAt").asText()).endsWith("Z");
        assertThat(found.path("businessId").isNull()).isTrue();
        assertThat(found.path("deletionLockedUntil").isNull()).isTrue();
        assertThat(found.path("linkedProviders").size()).isZero();
        assertThat(output.getOut()).contains("support_action action=find_email").doesNotContain(email);
    }

    /** T1-C2. */
    @ParameterizedTest
    @ValueSource(booleans = {false, true})
    void previousEmailIsFoundThroughTheChangeLog(boolean messyInput) {
        UUID user = createUser();
        String old = "old" + unique() + "@x.az";
        String current = "new" + unique() + "@y.az";
        setEmail(user, current);
        Instant changed = now().minus(Duration.ofDays(3));
        logChange(user, old, current, changed);

        JsonNode found = only(byEmail(messyInput ? "  Old" + old.substring(3).replace("x.az", "X.AZ") + " " : old));

        assertThat(found.path("userId").asText()).isEqualTo(user.toString());
        assertThat(found.path("matchedBy").asText()).isEqualTo("previous_email");
        assertThat(found.path("emailChangedAt").asText()).isEqualTo(changed.toString());
        assertThat(found.path("lastEmailChangeAt").asText()).isEqualTo(changed.toString());
        assertThat(found.path("deletionLockedUntil").asText()).isEqualTo(changed.plus(Duration.ofDays(7)).toString());
    }

    /** §3.1 rules 3 and 4; an account that had and has the address again is listed once. */
    @Test
    void returnedEmailIsListedOnceWithProvidersAndNoLockAfterSevenDays() {
        UUID user = createUser();
        String email = email(user);
        logChange(user, email, "other@y.az", now().minus(Duration.ofDays(8)));
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), user, unique());

        JsonNode found = only(byEmail(email));

        assertThat(found.path("matchedBy").asText()).isEqualTo("current_email");
        assertThat(found.path("deletionLockedUntil").isNull()).isTrue();
        assertThat(found.path("linkedProviders").get(0).asText()).isEqualTo("google");
    }

    /**
     * QA (Idrak): scenario B/D of §3.1 rule 1 — the address now belongs to another account (re-registered by the master
     * after the thief moved the old account away). Both are listed, current owner and previous owner; audit without user.
     */
    @Test
    void addressNowOwnedByAnotherAccountListsBothOwners() {
        UUID stolen = createUser();
        UUID fresh = createUser();
        String address = "usta" + unique() + "@gmail.com";
        setEmail(stolen, "thief" + unique() + "@mail.ru");
        logChange(stolen, address, "thief@mail.ru", now().minus(Duration.ofDays(2)));
        setEmail(fresh, address);
        jdbc.update("UPDATE users SET created_at = ? WHERE id = ?", Timestamp.from(now().minus(Duration.ofDays(1))), fresh);
        jdbc.update("UPDATE users SET created_at = ? WHERE id = ?", Timestamp.from(now().minus(Duration.ofDays(400))), stolen);
        jdbc.update("DELETE FROM support_actions");

        Http response = byEmail(address);

        assertThat(response.status()).isEqualTo(200);
        assertThat(userIds(response)).containsExactly(stolen.toString(), fresh.toString());
        assertThat(response.json().path("results").get(0).path("matchedBy").asText()).isEqualTo("previous_email");
        assertThat(response.json().path("results").get(0).path("emailMasked").asText()).isEqualTo("t***@mail.ru");
        assertThat(response.json().path("results").get(1).path("matchedBy").asText()).isEqualTo("current_email");
        assertThat(response.json().path("results").get(1).path("emailChangedAt").isNull()).isTrue();
        assertThat(response.json().path("truncated").asBoolean()).isFalse();
        assertThat(jdbc.queryForMap("SELECT action, user_id, outcome FROM support_actions"))
                .containsEntry("action", "find_email").containsEntry("user_id", null).containsEntry("outcome", "ok");
    }

    /** T1-C3. */
    @Test
    void historicalSlugFindsTheAccountWithItsCurrentSlug() {
        UUID user = createMaster();
        String old = "kohne-" + unique();
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", old, business(user));

        JsonNode historical = only(bySlug(" " + old.toUpperCase() + " "));
        JsonNode current = only(bySlug(slug(user)));

        assertThat(historical.path("userId").asText()).isEqualTo(user.toString());
        assertThat(historical.path("matchedBy").asText()).isEqualTo("slug");
        assertThat(historical.path("slug").asText()).isEqualTo(slug(user));
        assertThat(historical.path("slugIsCurrent").asBoolean()).isFalse();
        assertThat(historical.path("bookingEnabled").asBoolean()).isTrue();
        assertThat(current.path("slugIsCurrent").asBoolean()).isTrue();
    }

    /** T1-C4. */
    @Test
    void slugOfADeletedAccountSaysSo() {
        UUID user = createMaster();
        String slug = slug(user);
        jdbc.update("DELETE FROM businesses WHERE id = ?", business(user));

        Http response = bySlug(slug);

        assertThat(response.status()).isEqualTo(200);
        assertThat(userIds(response)).isEmpty();
        assertThat(response.json().path("accountDeleted").asBoolean()).isTrue();
    }

    /** T1-C5 and T1-S1 (every mode; no full address, phone or display name in the raw body). */
    @Test
    void everyModeReturnsOnlyMaskedData(CapturedOutput output) {
        UUID user = createMaster();
        String email = "nigar" + unique() + "@mail.ru";
        String phone = phone();
        setEmail(user, email);
        jdbc.update("UPDATE businesses SET contact_phone = ?, display_name = 'Gizli Ad' WHERE id = ?", phone, business(user));
        logChange(user, "was" + unique() + "@x.az", email, now().minus(Duration.ofHours(1)));

        Http byPhone = search("{\"mode\":\"phone\",\"phone\":\"" + phone + "\"}");

        JsonNode found = null;
        for (JsonNode r : byPhone.json().path("results")) {
            if (r.path("userId").asText().equals(user.toString())) {
                found = r;
            }
        }
        assertThat(found).isNotNull();
        assertThat(found.path("matchedBy").asText()).isEqualTo("phone");
        assertThat(found.path("contactPhoneMasked").asText()).isEqualTo("+99450***4567");
        Pattern address = Pattern.compile("[^\"]*@");
        for (Http response : List.of(byPhone, byEmail(email), bySlug(slug(user)),
                masked("n", "mail.ru", now().minus(Duration.ofHours(2)), now()))) {
            assertThat(userIds(response)).contains(user.toString());
            assertThat(address.matcher(response.body()).results().map(m -> m.group()))
                    .allMatch(local -> local.matches("[a-z0-9]\\*\\*\\*@"));
            assertThat(response.body()).doesNotContain(phone).doesNotContainPattern("\\+994[0-9]{9}")
                    .doesNotContain("Gizli");
        }
        assertThat(output.getOut()).doesNotContain(email).doesNotContain(phone);
    }

    /** T1-C6. */
    @Test
    void maskedSearchMatchesOnlyChangesInsideTheWindow() {
        String domain = "d" + unique() + ".ru";
        UUID inside = createUser();
        UUID outside = createUser();
        UUID otherChar = createUser();
        setEmail(inside, "nina@" + domain);
        setEmail(outside, "nata@" + domain);
        setEmail(otherChar, "anna@" + domain);
        Instant changed = now().minus(Duration.ofHours(1));
        logChange(inside, "a@x.az", "nina@" + domain, changed);
        logChange(outside, "b@x.az", "nata@" + domain, now().minus(Duration.ofHours(30)));
        logChange(otherChar, "c@x.az", "anna@" + domain, changed);

        JsonNode found = only(masked("n", domain.toUpperCase(), now().minus(Duration.ofHours(2)), now()));

        assertThat(found.path("userId").asText()).isEqualTo(inside.toString());
        assertThat(found.path("matchedBy").asText()).isEqualTo("masked_email");
        assertThat(found.path("emailChangedAt").asText()).isEqualTo(changed.toString());
    }

    /** T1-C9: the script's time format without seconds is accepted; wildcards and quotes are rejected. */
    @Test
    void maskedInputCannotCarryWildcards() {
        Instant now = now();
        for (String[] bad : new String[][] {{"_", "x.az"}, {"%", "x.az"}, {"a", "%"}, {"a", "x.az'"}, {"a", "mail"},
                {"a", "_.az"}, {"a", "%.az"}}) {
            Http response = masked(bad[0], bad[1], now.minusSeconds(60), now);
            assertThat(response.status()).as(bad[0] + " " + bad[1]).isEqualTo(400);
            assertThat(response.code()).isEqualTo("VALIDATION_ERROR");
        }
        String minute = now.minus(Duration.ofHours(1)).truncatedTo(ChronoUnit.MINUTES).toString().replace(":00Z", "Z");
        assertThat(search("{\"mode\":\"masked\",\"firstChar\":\"a\",\"domain\":\"x.az\",\"changedFrom\":\"" + minute
                + "\",\"changedTo\":\"" + now + "\"}").status()).isEqualTo(200);
    }

    /** T1-C7 and T1-S2 (several results: no user_id). */
    @Test
    void moreThanTenMatchesAreTruncatedInCreationOrder() {
        String phone = "+994559990000";
        List<String> expected = new ArrayList<>();
        for (int i = 0; i < 12; i++) {
            UUID user = createMaster();
            jdbc.update("UPDATE businesses SET contact_phone = ? WHERE id = ?", phone, business(user));
            jdbc.update("UPDATE users SET created_at = ? WHERE id = ?",
                    Timestamp.from(now().minus(Duration.ofDays(100 - i))), user);
            expected.add(user.toString());
        }
        jdbc.update("DELETE FROM support_actions");

        Http response = search("{\"mode\":\"phone\",\"phone\":\"" + phone + "\"}");

        assertThat(userIds(response)).containsExactlyElementsOf(expected.subList(0, 10));
        assertThat(response.json().path("truncated").asBoolean()).isTrue();
        assertThat(jdbc.queryForMap("SELECT action, user_id, outcome FROM support_actions"))
                .containsEntry("action", "find_phone").containsEntry("user_id", null).containsEntry("outcome", "ok");
    }

    /** T1-C8. */
    @Test
    void nothingFoundIsAnEmptyList() {
        for (Http response : List.of(byEmail("nobody" + unique() + "@x.az"), bySlug("yox-" + unique()),
                search("{\"mode\":\"phone\",\"phone\":\"+994109999999\"}"))) {
            assertThat(response.status()).isEqualTo(200);
            assertThat(userIds(response)).isEmpty();
            assertThat(response.json().path("accountDeleted").asBoolean()).isFalse();
            assertThat(response.json().path("truncated").asBoolean()).isFalse();
        }
    }

    /** T1-S2: one row per search, the user only for a single result, the input in no column. */
    @Test
    void everySearchWritesOneAuditRowWithoutTheInput() {
        UUID user = createMaster();
        String email = email(user);
        jdbc.update("DELETE FROM support_actions");

        byEmail(email);
        bySlug(slug(user));
        masked("z", "nobody.az", now().minusSeconds(60), now());

        List<Map<String, Object>> rows = jdbc.queryForList("SELECT * FROM support_actions ORDER BY action");
        assertThat(rows).extracting(r -> r.get("action")).containsExactly("find_email", "find_masked", "find_slug");
        assertThat(rows).extracting(r -> r.get("user_id")).containsExactly(user, null, user);
        assertThat(rows).extracting(r -> r.get("outcome")).containsOnly("ok");
        assertThat(rows.toString()).doesNotContain(email).doesNotContain(slug(user)).doesNotContain("nobody.az");
    }
}
