package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.auth.AccountCreationService;
import app.sheasy.auth.AppLocale;
import app.sheasy.auth.NewAccount;
import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.util.AopTestUtils;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.support.TransactionTemplate;

/** QA boundary cases for PROFILE-02 (Idrak): lengths, suffix -99, transliteration, change limit, availability, brand tokens. */
class SlugQaBoundaryTest extends IntegrationTest {

    @Autowired
    AccountCreationService accountCreation;

    @Autowired
    JwtService jwtService;

    @Autowired
    SlugService slugs;

    @Autowired
    TransactionTemplate transactions;

    record Master(UUID user, UUID business) {
    }

    Master master() {
        UUID user = accountCreation.create(new NewAccount("q" + UUID.randomUUID().toString().replace("-", "") + "@example.com",
                AppLocale.az, "2026-12-01", "2026-12-01", "email"));
        return new Master(user, jdbc.queryForObject("SELECT business_id FROM business_members WHERE user_id = ?", UUID.class, user));
    }

    String slugOf(Master master) {
        return jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, master.business());
    }

    int slugEvents(Master master) {
        return jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'slug.changed'",
                Integer.class, master.business());
    }

    MvcResult change(Master master, String slug) throws Exception {
        return mvc.perform(put("/v1/me/profile/slug").header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(master.user()))
                .contentType(MediaType.APPLICATION_JSON).content("{\"slug\":\"" + slug + "\"}")).andReturn();
    }

    MvcResult setName(Master master, String name) throws Exception {
        return mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(master.user()))
                .contentType(MediaType.APPLICATION_JSON).content("{\"displayName\":\"" + name + "\"}")).andReturn();
    }

    JsonNode available(Master master, String slug) throws Exception {
        MvcResult result = mvc.perform(get("/v1/me/profile/slug-availability").param("slug", slug)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(master.user()))).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return SpecSchemaContract.assertConforms("SlugAvailabilityResponse", result.getResponse().getContentAsString());
    }

    static void ok(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(200);
        SpecSchemaContract.assertConforms("MeResponse", body);
    }

    static void error(MvcResult result, int status, String code) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(status);
        assertThat(ErrorResponseContract.assertConforms(body).path("code").asText()).isEqualTo(code);
    }

    /** Frees exactly these slugs (test only: the no-delete trigger is off for this one transaction, as in SlugApiTest). */
    void release(String... exact) {
        transactions.executeWithoutResult(status -> {
            for (String slug : exact) {
                jdbc.update("DELETE FROM businesses WHERE id IN (SELECT business_id FROM business_slugs WHERE slug = ?)", slug);
            }
            jdbc.execute("SET LOCAL session_replication_role = replica");
            for (String slug : exact) {
                jdbc.update("DELETE FROM business_slugs WHERE slug = ?", slug);
            }
        });
    }

    /** Occupies a slug as an orphan (deleted account): taken for everybody. */
    void occupy(String slug) {
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, NULL, 'manual')", slug);
    }

    static String letters(int count) {
        StringBuilder text = new StringBuilder();
        ThreadLocalRandom.current().ints(count, 'a', 'z' + 1).forEach(text::appendCodePoint);
        return text.toString();
    }

    static String cut(String text, int max) {
        return (text.length() > max ? text.substring(0, max) : text).replaceAll("-+$", "");
    }

    /** Candidate n of rule 5 for {@code base} (1 = base itself). */
    static String candidate(String base, int n) {
        String suffix = n == 1 ? "" : "-" + n;
        return cut(base, 30 - suffix.length()) + suffix;
    }

    // ───────────── format boundaries ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"a-1", "123", "1-2"})
    void threeCharacterSlugsAndDigitsOnlyAreValid(String slug) throws Exception {
        release(slug);
        Master owner = master();
        assertThat(available(owner, slug).path("available").asBoolean()).isTrue();
        ok(change(owner, slug));
        assertThat(slugOf(owner)).isEqualTo(slug);
        assertThat(available(master(), slug).path("reason").asText()).isEqualTo("taken");
    }

    @ParameterizedTest
    @ValueSource(strings = {"12", "a-", "-1-", "a--1"})
    void twoCharactersOrBadHyphensAreInvalid(String slug) throws Exception {
        error(change(master(), slug), 400, "SLUG_INVALID");
    }

    // ───────────── regeneration from the name: suffixes ─────────────

    @ParameterizedTest
    @ValueSource(ints = {29, 30})
    void aLongBaseGetsSuffixMinus99WithinThirtyCharactersAndAllTakenKeepsTheRandomSlug(int length) throws Exception {
        String base = letters(length);
        for (int n = 1; n <= 98; n++) {
            occupy(candidate(base, n));
        }
        Master first = master();
        ok(setName(first, base));
        String expected = base.substring(0, 27) + "-99";
        assertThat(slugOf(first)).isEqualTo(expected).hasSize(30);

        Master second = master();
        String random = slugOf(second);
        ok(setName(second, base));
        assertThat(slugOf(second)).isEqualTo(random);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM business_slugs WHERE business_id = ?", Integer.class, second.business()))
                .isEqualTo(1);
        assertThat(slugEvents(first) + slugEvents(second)).isZero();
    }

    @Test
    void aCutEndingInAHyphenIsTrimmedBeforeTheSuffix() throws Exception {
        String word = letters(26);
        String base = word + "-abc";
        for (int n = 1; n <= 9; n++) {
            occupy(candidate(base, n));
        }
        assertThat(candidate(base, 2)).isEqualTo(word + "-a-2");
        Master master = master();
        ok(setName(master, word + " Abc"));
        assertThat(slugOf(master)).isEqualTo(word + "-10");
    }

    // ───────────── regeneration from the name: letters ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"李娜", "ნინო", "Ə'-.", "Ъь"})
    void aNameWithoutTransliterableLettersKeepsTheRandomSlug(String name) throws Exception {
        Master master = master();
        String random = slugOf(master);
        ok(setName(master, name));
        assertThat(slugOf(master)).isEqualTo(random);
    }

    @ParameterizedTest
    @ValueSource(strings = {"💅 Nails", "!!!", "Aynur 2"})
    void emojiDigitsOrSymbolsInTheNameAreRejectedByTheProfileAndTheSlugStays(String name) throws Exception {
        Master master = master();
        String random = slugOf(master);
        error(setName(master, name), 400, "VALIDATION_ERROR");
        assertThat(slugOf(master)).isEqualTo(random);
    }

    @ParameterizedTest
    @ValueSource(strings = {
            "Aynur Щёкина=aynur-shchyokina",
            "Щёкина Подъячева=shchyokina-podyacheva",
            "Gülnarə Объёмова=gulnare-obyomova",
            "İlahə Şükürova=ilahe-sukurova",
            "ЁЩЪ Ağa=yoshch-aga",
            "O'Neil Ayan=o-neil-ayan"})
    void mixedAzerbaijaniAndRussianNamesAreTransliterated(String pair) throws Exception {
        String name = pair.substring(0, pair.indexOf('='));
        String slug = pair.substring(pair.indexOf('=') + 1);
        release(slug);
        Master master = master();
        ok(setName(master, name));
        assertThat(slugOf(master)).isEqualTo(slug);
    }

    // ───────────── change limit (rule 6) ─────────────

    /** Bounds of the expected Retry-After, computed like the service: oldest of the last 3 events + 30 days − now. */
    long[] retryAfterBounds(Master master, Instant before, Instant after) {
        Instant oldest = jdbc.queryForObject("SELECT occurred_at FROM domain_events WHERE business_id = ? AND event_type = 'slug.changed' "
                + "ORDER BY occurred_at DESC OFFSET 2 LIMIT 1", OffsetDateTime.class, master.business()).toInstant();
        Instant free = oldest.plus(Duration.ofDays(30));
        return new long[] {(Duration.between(after, free).toMillis() + 999) / 1000, (Duration.between(before, free).toMillis() + 999) / 1000};
    }

    long limited(Master master) throws Exception {
        String slugBefore = slugOf(master);
        int eventsBefore = slugEvents(master);
        Instant before = clock.instant();
        MvcResult result = change(master, unique("over"));
        Instant after = clock.instant();
        error(result, 429, "SLUG_CHANGE_LIMIT");
        long retryAfter = Long.parseLong(result.getResponse().getHeader(HttpHeaders.RETRY_AFTER));
        long[] bounds = retryAfterBounds(master, before, after);
        assertThat(retryAfter).isBetween(Math.max(1, bounds[0]), bounds[1]);
        assertThat(slugOf(master)).isEqualTo(slugBefore);
        assertThat(slugEvents(master)).isEqualTo(eventsBefore);
        return retryAfter;
    }

    @Test
    void theLimitIsARollingWindowAndRetryAfterIsExactInSeconds() throws Exception {
        Master master = master();
        ok(change(master, unique("one")));
        clock.advance(Duration.ofDays(10));
        ok(change(master, unique("two")));
        clock.advance(Duration.ofDays(10));
        ok(change(master, unique("three")));
        clock.advance(Duration.ofDays(5));

        long retryAfter = limited(master);
        assertThat(retryAfter).isBetween(Duration.ofDays(5).toSeconds() - 60, Duration.ofDays(5).toSeconds());

        clock.advance(Duration.ofSeconds(retryAfter - 3));
        assertThat(limited(master)).isBetween(1L, 3L);
        clock.advance(Duration.ofSeconds(3));
        ok(change(master, unique("four")));

        // Window now holds changes two (day 10), three (day 20), four (day 30): the next one waits until day 40.
        clock.advance(Duration.ofDays(1));
        assertThat(limited(master)).isBetween(Duration.ofDays(9).toSeconds() - 60, Duration.ofDays(9).toSeconds());
        assertThat(slugEvents(master)).isEqualTo(4);
    }

    @Test
    void refusedAttemptsNoOpsAndNameRegenerationDoNotUseTheLimit() throws Exception {
        Master other = master();
        String taken = unique("taken");
        ok(change(other, taken));

        Master master = master();
        ok(setName(master, "Q" + letters(12)));
        ok(change(master, unique("one")));
        ok(change(master, unique("two")));
        error(change(master, taken), 409, "SLUG_TAKEN");
        error(change(master, "a_b"), 400, "SLUG_INVALID");
        error(change(master, "admin"), 400, "SLUG_RESERVED");
        ok(change(master, slugOf(master)));
        assertThat(slugEvents(master)).isEqualTo(2);

        ok(change(master, unique("three")));
        limited(master);
    }

    // ───────────── availability (rule 7) ─────────────

    @Test
    void availabilityLowerCasesButDoesNotTrim() throws Exception {
        Master owner = master();
        String slug = unique("Mine");
        ok(change(owner, slug));
        String lower = slug.toLowerCase();

        JsonNode own = available(owner, slug.toUpperCase());
        assertThat(own.path("slug").asText()).isEqualTo(lower);
        assertThat(own.path("available").asBoolean()).isTrue();

        Master other = master();
        assertThat(available(other, slug.toUpperCase()).path("reason").asText()).isEqualTo("taken");
        assertThat(available(other, "BLOG").path("reason").asText()).isEqualTo("reserved");
        for (String spaced : new String[] {" " + lower, lower + " ", "ay nur", "\taynur"}) {
            JsonNode result = available(other, spaced);
            assertThat(result.path("slug").asText()).isEqualTo(spaced.toLowerCase());
            assertThat(result.path("reason").asText()).as("[%s]", spaced).isEqualTo("invalid");
        }
        error(change(other, " " + unique("x")), 400, "SLUG_INVALID");
    }

    // ───────────── reserved words vs brand tokens (rule 2, D-77, D-78) ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"asheasy", "sheasyb", "xbirbanky", "s-h-e-a-s-y", "kapitalbankaz", "a-kapitalbank", "b1rpay",
            "kapita1bank", "sh3a5y", "bi-rp-ay", "birpay1", "k4pit4lb4nk", "she4sy-nails",
            // D-78: adjacent whole words that are exactly the token
            "she-asy", "sh-e-asy", "my-she-asy-az", "kapital-bank-az", "x-bir-pay",
            // D-79: adjacent whole words that are the token with one extra letter at the start or the end
            "kapital-banka", "akapital-bank", "ashe-asy", "kapital-bank1", "kapit-albanka", "she-asya"})
    void brandTokensAreReservedAnywhereIncludingBoundaries(String slug) {
        assertThat(slugs.isReserved(slug)).as(slug).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"pay-studio", "paylas", "payiz-nails", "bankir", "kapital-studio", "blogger", "admins", "supporter",
            "usta-aynur", "api-nails", "helpme", "sabir-nails", "she-nails", "easy-lash", "lash-studio", "aynur-easy",
            // D-78, D-79: the token crosses a word boundary and the words are not the token ± one letter at an end
            "sabir-bank", "sabir-pay", "lash-easy-2", "akapital-banka"})
    void reservedWordsBlockOnlyAsAWholeSlug(String slug) {
        assertThat(slugs.isReserved(slug)).as(slug).isFalse();
    }

    /**
     * Product finding (report PROFILE-02-qa.md), fixed by D-78: brand tokens are looked for in the words of the slug, so
     * these real business/person names are allowed (no token inside a word, no adjacent whole words that make one).
     */
    @ParameterizedTest
    @ValueSource(strings = {"lash-easy", "polish-easy", "fresh-easy", "brow-lash-easy", "ayshe-asya", "sabir-payizova",
            "cabir-paytaxt", "kebir-bank", "sabir-bank", "sabir-pay", "lash-easy-2"})
    void realNamesAcrossWordsAreNotBrandTokens(String slug) throws Exception {
        assertThat(slugs.isReserved(slug)).as(slug).isFalse();
        release(slug);
        ok(change(master(), slug));
    }

    /**
     * QA TECH-15: the accepted cost of D-79 rule 3. Two words that are a brand token plus one letter are blocked even when
     * they read as a name ("Ash Easy", "Abir Pay", AZ "bir payı"). Found by a sweep of AZ/RU/EN names; no frequent AZ or
     * RU master name was found in this class. Fixed here so that a change of the rule is a conscious one.
     */
    @ParameterizedTest
    @ValueSource(strings = {"ash-easy", "abir-pay", "abir-bank", "bir-payi", "bir-banka"})
    void namesThatAreABrandTokenPlusOneLetterAcrossWordsAreBlocked(String slug) throws Exception {
        assertThat(slugs.isReserved(slug)).as(slug).isTrue();
        error(change(master(), slug), 400, "SLUG_RESERVED");
    }

    @Test
    void aNameWithABrandTokenOnlyAcrossWordsGetsItsSlug() throws Exception {
        release("lash-easy");
        Master master = master();
        ok(setName(master, "Lash Easy"));
        assertThat(slugOf(master)).isEqualTo("lash-easy");
    }

    @Test
    void reservedWholeWordsArePassableWithAWordAround() throws Exception {
        ok(change(master(), unique("pay-studio")));
        ok(change(master(), unique("kapital-nails")));
    }

    static String unique(String prefix) {
        return prefix + "-" + UUID.randomUUID().toString().replace("-", "").substring(0, 10);
    }

    /** TECH-14: a random draw of {@code usta-sheasy} (a brand token) is skipped, the next draw is reserved instead. */
    @Test
    void aRandomSlugThatIsABrandTokenIsSkipped() {
        Object target = AopTestUtils.getUltimateTargetObject(slugs);
        SecureRandom original = (SecureRandom) ReflectionTestUtils.getField(target, "random");
        String first = "sheasy";
        SecureRandom scripted = new SecureRandom() {
            int i;

            @Override
            public int nextInt(int bound) {
                return i < first.length() ? "abcdefghijklmnopqrstuvwxyz0123456789".indexOf(first.charAt(i++)) : original.nextInt(bound);
            }
        };
        ReflectionTestUtils.setField(target, "random", scripted);
        try {
            String slug = slugOf(master());
            assertThat(slug).startsWith("usta-").isNotEqualTo("usta-sheasy");
            assertThat(jdbc.queryForObject("SELECT count(*) FROM business_slugs WHERE slug = 'usta-sheasy'", Integer.class)).isZero();
        } finally {
            ReflectionTestUtils.setField(target, "random", original);
        }
    }
}
