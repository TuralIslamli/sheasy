package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.auth.AccountCreationService;
import app.sheasy.auth.AppLocale;
import app.sheasy.auth.NewAccount;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.support.TransactionTemplate;

/** PROFILE-02 acceptance criteria: random slug, regeneration from the name, manual change, availability, resolution. */
class SlugApiTest extends IntegrationTest {

    @Autowired
    AccountCreationService accountCreation;

    @Autowired
    JwtService jwtService;

    @Autowired
    SlugService slugs;

    record Master(UUID user, UUID business) {
    }

    /** Issued per request: tests move the clock by days, past the access-token lifetime. */
    String token(Master master) {
        return jwtService.issueAccessToken(master.user());
    }

    /** A master created by the real sign-up path, so the slug is a fresh random {@code usta-xxxxxx}. */
    Master master() {
        UUID user = accountCreation.create(new NewAccount("s" + UUID.randomUUID().toString().replace("-", "") + "@example.com",
                AppLocale.az, "2026-12-01", "2026-12-01", "email"));
        UUID business = jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ?", UUID.class, user);
        return new Master(user, business);
    }

    /** Unique valid slug for tests that do not need an exact value. */
    static String unique(String prefix) {
        return prefix + "-" + UUID.randomUUID().toString().replace("-", "").substring(0, 10);
    }

    @Autowired
    TransactionTemplate transactions;

    /**
     * Frees slugs starting with {@code prefix} (and deletes their businesses), so exact-value ACs are repeatable. Test only:
     * slug rows are never deleted ({@code business_slugs_no_delete_trg}), so the triggers are switched off for this one
     * transaction ({@code session_replication_role}, needs the superuser of the test database).
     */
    void free(String prefix) {
        transactions.executeWithoutResult(status -> {
            jdbc.update("DELETE FROM businesses WHERE id IN (SELECT business_id FROM business_slugs WHERE slug LIKE ?)", prefix + "%");
            jdbc.execute("SET LOCAL session_replication_role = replica");
            jdbc.update("DELETE FROM business_slugs WHERE slug LIKE ?", prefix + "%");
        });
    }

    String slugOf(Master master) {
        return jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, master.business());
    }

    int slugEvents(Master master) {
        return jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'slug.changed'",
                Integer.class, master.business());
    }

    MvcResult putSlug(Master master, String body) throws Exception {
        return mvc.perform(put("/v1/me/profile/slug").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(master))
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult change(Master master, String slug) throws Exception {
        return putSlug(master, "{\"slug\":\"" + slug + "\"}");
    }

    void setName(Master master, String name) throws Exception {
        MvcResult result = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(master))
                .contentType(MediaType.APPLICATION_JSON).content("{\"displayName\":\"" + name + "\"}")).andReturn();
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(200);
    }

    MvcResult availability(Master master, String slug) throws Exception {
        return mvc.perform(get("/v1/me/profile/slug-availability").param("slug", slug)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token(master))).andReturn();
    }

    JsonNode available(Master master, String slug) throws Exception {
        MvcResult result = availability(master, slug);
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return SpecSchemaContract.assertConforms("SlugAvailabilityResponse", result.getResponse().getContentAsString());
    }

    JsonNode ok(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(200);
        return SpecSchemaContract.assertConforms("MeResponse", body);
    }

    static void error(MvcResult result, int status, String code) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(status);
        assertThat(ErrorResponseContract.assertConforms(body).path("code").asText()).isEqualTo(code);
    }

    // ───────────── random slug (rule 4) ─────────────

    @Test
    void signUpReservesARandomSlugForTheNewBusiness() {
        Master master = master();
        String slug = slugOf(master);
        assertThat(slug).matches("^usta-[a-z0-9]{6}$");
        assertThat(jdbc.queryForMap("SELECT business_id, source FROM business_slugs WHERE slug = ?", slug))
                .containsEntry("business_id", master.business()).containsEntry("source", "random");
    }

    // ───────────── validation (rules 1, 2) ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"ab", "-aynur", "aynur-", "ay--nur", "aynur_1", "abcdefghijabcdefghijabcdefghija", " aynur", ""})
    void invalidFormatIsSlugInvalid(String slug) throws Exception {
        Master master = master();
        error(change(master, slug), 400, "SLUG_INVALID");
        assertThat(available(master, slug).path("reason").asText()).isEqualTo("invalid");
        assertThat(slugEvents(master)).isZero();
    }

    @Test
    void thirtyCharactersAreValid() throws Exception {
        Master master = master();
        String slug = unique("a").substring(0, 12) + "-abcdefghijabcdefg";
        assertThat(slug).hasSize(30);
        ok(change(master, slug));
        assertThat(slugOf(master)).isEqualTo(slug);
    }

    @Test
    void slugIsStoredLowerCased() throws Exception {
        Master master = master();
        String slug = unique("Aynur-Nails");
        JsonNode me = ok(change(master, slug));
        assertThat(slugOf(master)).isEqualTo(slug.toLowerCase());
        assertThat(me.path("profile").path("slug").asText()).isEqualTo(slug.toLowerCase());
        assertThat(me.path("profile").path("slugCustomized").asBoolean()).isTrue();
        assertThat(available(master, slug.toUpperCase()).path("slug").asText()).isEqualTo(slug.toLowerCase());
    }

    @ParameterizedTest
    @ValueSource(strings = {"blog", "usta", "kapitalbank", "rasmi", "sheasy-support", "support-team", "SHEASY-x1", "birbank",
            // Leyla F-1: brand tokens anywhere, without '-', with look-alike digits
            "sheasyaz", "official-sheasy", "my-sheasy", "kapital-bank", "kapitalbank-az", "bir-bank", "she4sy", "kap1talbank",
            "birpay-az", "5he45y", "usta-sheasy",
            // Leyla F-2
            "destek", "no-reply", "pay", "podderzhka", "delete-account"})
    void reservedWordsAndPrefixesAreSlugReserved(String slug) throws Exception {
        Master master = master();
        error(change(master, slug), 400, "SLUG_RESERVED");
        JsonNode result = available(master, slug);
        assertThat(result.path("available").asBoolean()).isFalse();
        assertThat(result.path("reason").asText()).isEqualTo("reserved");
    }

    @Test
    void missingNullOrNonStringSlugIsValidationError() throws Exception {
        Master master = master();
        for (String body : List.of("{}", "{\"slug\":null}", "{\"slug\":123}", "{\"slug\":[\"aynur\"]}", "{\"slug\":{}}", "{\"slug\":true}")) {
            error(putSlug(master, body), 400, "VALIDATION_ERROR");
        }
        error(putSlug(master, "not json"), 400, "VALIDATION_ERROR");
        error(mvc.perform(get("/v1/me/profile/slug-availability").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(master)))
                .andReturn(), 400, "VALIDATION_ERROR");
    }

    @Test
    void bothEndpointsNeedAToken() throws Exception {
        error(mvc.perform(put("/v1/me/profile/slug").contentType(MediaType.APPLICATION_JSON).content("{\"slug\":\"aynur\"}"))
                .andReturn(), 401, "UNAUTHORIZED");
        error(mvc.perform(get("/v1/me/profile/slug-availability").param("slug", "aynur")).andReturn(), 401, "UNAUTHORIZED");
    }

    // ───────────── regeneration from the name (rule 5) ─────────────

    @Test
    void azerbaijaniNameOnAFreshAccountGivesTransliteratedSlugWithoutEvent() throws Exception {
        free("aynur-memmedova");
        Master master = master();
        setName(master, "Aynur Məmmədova");
        assertThat(slugOf(master)).isEqualTo("aynur-memmedova");
        assertThat(jdbc.queryForObject("SELECT source FROM business_slugs WHERE slug = 'aynur-memmedova'", String.class))
                .isEqualTo("name");
        assertThat(jdbc.queryForObject("SELECT slug_customized FROM businesses WHERE id = ?", Boolean.class, master.business()))
                .isFalse();
        assertThat(slugEvents(master)).isZero();
    }

    @Test
    void russianNameIsTransliterated() throws Exception {
        free("aynur-mamedova");
        Master master = master();
        setName(master, "Айнур Мамедова");
        assertThat(slugOf(master)).isEqualTo("aynur-mamedova");
    }

    @Test
    void takenNameSlugGetsANumberSuffix() throws Exception {
        free("aynur-memmedova");
        Master first = master();
        setName(first, "Aynur Məmmədova");
        Master second = master();
        setName(second, "Aynur Məmmədova");
        assertThat(slugOf(first)).isEqualTo("aynur-memmedova");
        assertThat(slugOf(second)).isEqualTo("aynur-memmedova-2");
    }

    @Test
    void reservedNameSlugGetsANumberSuffix() throws Exception {
        free("blog-");
        Master master = master();
        setName(master, "Blog");
        assertThat(slugOf(master)).isEqualTo("blog-2");
    }

    @Test
    void longNameIsCutSoThatSuffixFitsInThirtyCharacters() throws Exception {
        StringBuilder letters = new StringBuilder();
        java.util.concurrent.ThreadLocalRandom.current().ints(20, 'a', 'z' + 1).forEach(letters::appendCodePoint);
        String name = "Aynur " + letters + " Məmmədova";
        String base = "aynur-" + letters + "-mem";
        Master first = master();
        setName(first, name);
        Master second = master();
        setName(second, name);
        assertThat(slugOf(first)).isEqualTo(base);
        assertThat(slugOf(second)).isEqualTo("aynur-" + letters + "-m-2");
    }

    @Test
    void secondNameChangeKeepsTheNameSlug() throws Exception {
        free("aynur-memmedova");
        Master master = master();
        setName(master, "Aynur Məmmədova");
        setName(master, "Aynur Studio");
        assertThat(slugOf(master)).isEqualTo("aynur-memmedova");
    }

    /** Leyla F-7: «still random» is the source of the current slug, not the usta-xxxxxx pattern. */
    @Test
    void nameShapedLikeARandomSlugIsANameSlugAndIsNotRegeneratedAgain() throws Exception {
        free("usta-abcdef");
        Master master = master();
        setName(master, "Usta Abcdef");
        assertThat(slugOf(master)).isEqualTo("usta-abcdef");
        assertThat(jdbc.queryForObject("SELECT source FROM business_slugs WHERE slug = 'usta-abcdef'", String.class)).isEqualTo("name");
        setName(master, "Aynur Məmmədova");
        assertThat(slugOf(master)).isEqualTo("usta-abcdef");
    }

    @Test
    void nameAfterAManualChangeKeepsTheManualSlug() throws Exception {
        Master master = master();
        String slug = unique("manual");
        ok(change(master, slug));
        setName(master, "Aynur Məmmədova");
        assertThat(slugOf(master)).isEqualTo(slug);
    }

    @ParameterizedTest
    @ValueSource(strings = {"Əə", "Support Team"})
    void tooShortOrReservedByPrefixNameKeepsTheRandomSlug(String name) throws Exception {
        Master master = master();
        String random = slugOf(master);
        setName(master, name);
        assertThat(slugOf(master)).isEqualTo(random);
    }

    /** TECH-17: a name with a brand token is rejected by the profile before the slug, so the random slug stays. */
    @ParameterizedTest
    @ValueSource(strings = {"Sheasy Team", "Kapital Bank"})
    void brandNameIsRejectedAndKeepsTheRandomSlug(String name) throws Exception {
        Master master = master();
        String random = slugOf(master);
        MvcResult result = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(master))
                .contentType(MediaType.APPLICATION_JSON).content("{\"displayName\":\"" + name + "\"}")).andReturn();
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(400);
        assertThat(body).contains("\"field\":\"displayName\"", "\"code\":\"reserved\"");
        assertThat(slugOf(master)).isEqualTo(random);
    }

    // ───────────── manual change (rules 3, 6) ─────────────

    @Test
    void manualChangeWritesOneEventAndOldSlugsKeepResolving() throws Exception {
        free("aynur-memmedova");
        free("aynur-nails");
        Master master = master();
        String random = slugOf(master);
        setName(master, "Aynur Məmmədova");

        JsonNode me = ok(change(master, "aynur-nails"));

        assertThat(me.path("profile").path("slug").asText()).isEqualTo("aynur-nails");
        assertThat(slugEvents(master)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT properties::text FROM domain_events WHERE business_id = ? AND event_type = 'slug.changed'",
                String.class, master.business())).isEqualTo("{}");
        // Rule 8 resolver (the HTTP AC GET /v1/public/masters/aynur-memmedova closes in BOOKING-01).
        for (String old : List.of("aynur-memmedova", "AYNUR-MEMMEDOVA", random, "aynur-nails")) {
            UUID business = slugs.resolve(old);
            assertThat(business).isEqualTo(master.business());
            assertThat(jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business)).isEqualTo("aynur-nails");
        }
    }

    @Test
    void sameSlugAsCurrentIsANoOpAndNotCounted() throws Exception {
        Master master = master();
        String random = slugOf(master);
        JsonNode me = ok(change(master, random.toUpperCase()));
        assertThat(me.path("profile").path("slugCustomized").asBoolean()).isFalse();
        assertThat(slugEvents(master)).isZero();
    }

    @Test
    void masterMaySwitchBackToAnOwnHistoricalSlugAndItCounts() throws Exception {
        Master master = master();
        String first = unique("first");
        ok(change(master, first));
        ok(change(master, unique("second")));
        assertThat(available(master, first).path("available").asBoolean()).isTrue();
        ok(change(master, first));
        assertThat(slugOf(master)).isEqualTo(first);
        assertThat(slugEvents(master)).isEqualTo(3);
        error(change(master, unique("fourth")), 429, "SLUG_CHANGE_LIMIT");
    }

    @Test
    void fourthChangeWithinThirtyDaysIsLimitedUntilTheOldestLeavesTheWindow() throws Exception {
        Master master = master();
        ok(change(master, unique("one")));
        clock.advance(Duration.ofDays(1));
        ok(change(master, unique("two")));
        ok(change(master, unique("three")));
        clock.advance(Duration.ofDays(1));

        MvcResult limited = change(master, unique("four"));

        error(limited, 429, "SLUG_CHANGE_LIMIT");
        long retryAfter = Long.parseLong(limited.getResponse().getHeader(HttpHeaders.RETRY_AFTER));
        assertThat(retryAfter).isBetween(Duration.ofDays(28).toSeconds() - 60, Duration.ofDays(28).toSeconds());
        assertThat(slugEvents(master)).isEqualTo(3);

        clock.advance(Duration.ofSeconds(retryAfter + 1));
        ok(change(master, unique("five")));
    }

    // ───────────── taken (rule 3) and security ─────────────

    @Test
    void currentAndHistoricalSlugsOfAnotherMasterAreTaken() throws Exception {
        Master a = master();
        Master b = master();
        String old = unique("old");
        String current = unique("current");
        ok(change(a, old));
        ok(change(a, current));

        for (String slug : List.of(old, current)) {
            error(change(b, slug), 409, "SLUG_TAKEN");
            JsonNode result = available(b, slug);
            assertThat(result.path("available").asBoolean()).isFalse();
            assertThat(result.path("reason").asText()).isEqualTo("taken");
        }
        assertThat(slugs.resolve(old)).isEqualTo(a.business());
        assertThat(slugEvents(b)).isZero();
    }

    @Test
    void slugOfADeletedAccountStaysTakenAndDoesNotResolve() throws Exception {
        Master gone = master();
        String slug = unique("gone");
        ok(change(gone, slug));
        jdbc.update("DELETE FROM businesses WHERE id = ?", gone.business());
        assertThat(jdbc.queryForObject("SELECT business_id IS NULL FROM business_slugs WHERE slug = ?", Boolean.class, slug)).isTrue();

        Master other = master();
        error(change(other, slug), 409, "SLUG_TAKEN");
        assertThat(available(other, slug).path("reason").asText()).isEqualTo("taken");
        ApiException notFound = (ApiException) catchThrowable(() -> slugs.resolve(slug));
        assertThat(notFound.code()).isEqualTo(ErrorCode.MASTER_NOT_FOUND);
    }

    @Test
    void unknownSlugDoesNotResolve() {
        for (String slug : new String[] {unique("nobody"), null}) {
            ApiException notFound = (ApiException) catchThrowable(() -> slugs.resolve(slug));
            assertThat(notFound.code()).isEqualTo(ErrorCode.MASTER_NOT_FOUND);
        }
    }

    @Test
    void twoParallelPutsOfTheSameSlugGiveOne200AndOne409() throws Exception {
        String slug = unique("race");
        Master a = master();
        Master b = master();
        ExecutorService pool = Executors.newFixedThreadPool(2);
        CyclicBarrier barrier = new CyclicBarrier(2);
        List<MvcResult> results = new ArrayList<>();
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (Master master : List.of(a, b)) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return change(master, slug);
                }));
            }
            for (Future<MvcResult> future : futures) {
                results.add(future.get(60, TimeUnit.SECONDS));
            }
        } finally {
            pool.shutdownNow();
        }

        assertThat(results.stream().map(r -> r.getResponse().getStatus())).containsExactlyInAnyOrder(200, 409);
        for (MvcResult result : results) {
            if (result.getResponse().getStatus() == 409) {
                error(result, 409, "SLUG_TAKEN");
            }
        }
        UUID owner = jdbc.queryForObject("SELECT business_id FROM business_slugs WHERE slug = ?", UUID.class, slug);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM businesses WHERE slug = ?", Integer.class, slug)).isEqualTo(1);
        assertThat(slugOf(owner.equals(a.business()) ? a : b)).isEqualTo(slug);
    }

    // ───────────── availability (rule 7) ─────────────

    @Test
    void ownCurrentSlugAndAFreeSlugAreAvailable() throws Exception {
        Master master = master();
        JsonNode own = available(master, slugOf(master));
        assertThat(own.path("available").asBoolean()).isTrue();
        assertThat(own.has("reason")).isTrue();
        assertThat(own.path("reason").isNull()).isTrue();
        assertThat(available(master, unique("free")).path("available").asBoolean()).isTrue();
    }

    @Test
    void thirtyFirstAvailabilityCheckInAMinuteIsRateLimited() throws Exception {
        Master master = master();
        for (int i = 0; i < 30; i++) {
            available(master, "aynur");
        }
        MvcResult limited = availability(master, "aynur");
        error(limited, 429, "RATE_LIMITED");
        assertThat(Integer.parseInt(limited.getResponse().getHeader(HttpHeaders.RETRY_AFTER))).isBetween(1, 60);
        // Per user: another master is not affected.
        available(master(), "aynur");
    }
}
