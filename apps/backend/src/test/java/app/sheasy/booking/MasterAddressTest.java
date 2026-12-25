package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertTimeout;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** FB-11: the master's address, its validation, who sees it and where it must not appear. */
@ExtendWith(OutputCaptureExtension.class)
class MasterAddressTest extends BookingTestBase {

    private static final String MARKER = "Qzxaddrmarker küç. 12";

    private MvcResult patchProfile(Master m, Map<String, Object> body) throws Exception {
        return mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))
                .contentType(MediaType.APPLICATION_JSON).content(JSON.writeValueAsString(body))).andReturn();
    }

    private static JsonNode profile(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms("MeResponse", content).path("profile");
    }

    private JsonNode me(Master m) throws Exception {
        return profile(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn());
    }

    private JsonNode publicPage(Master m) throws Exception {
        MvcResult result = mvc.perform(get("/v1/public/masters/" + m.slug()).with(r -> {
            r.setRemoteAddr(randomIp());
            return r;
        })).andReturn();
        return SpecSchemaContract.assertConforms("PublicMaster", result.getResponse().getContentAsString());
    }

    private static Map<String, Object> address(Object value) {
        Map<String, Object> body = new java.util.HashMap<>();
        body.put("address", value);
        return body;
    }

    private void assertRejected(Master m, Map<String, Object> body, String field, String code) throws Exception {
        MvcResult result = patchProfile(m, body);
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(400);
        JsonNode error = ErrorResponseContract.assertConforms(content);
        assertThat(error.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(error.path("details").path("fields").toString()).contains("\"field\":\"" + field + "\"", "\"code\":\"" + code + "\"");
    }

    @Test
    void newBusinessHasNoAddressAndShowsItOnlyAfterBooking() throws Exception {
        Master m = master();
        JsonNode profile = me(m);
        assertThat(profile.path("address").isNull()).isTrue();
        assertThat(profile.path("addressVisibility").asText()).isEqualTo("after_booking");
        assertThat(publicPage(m).path("address").isNull()).isTrue();
        JsonNode confirmation = created(book(m, body(m, WEDNESDAY_10)));
        assertThat(confirmation.path("master").has("address")).isTrue();
        assertThat(confirmation.path("master").path("address").isNull()).isTrue();
    }

    // Lengths are code points after normalization; the emoji is one code point and two chars. The last one is a letter.
    @ParameterizedTest
    @CsvSource({"a, 4, too_short", "a, 201, too_long", "😀, 4, too_short", "😀, 201, too_long"})
    void lengthOutsideTheLimitsIsRejected(String unit, int count, String code) throws Exception {
        assertRejected(master(), address(unit.repeat(count - 1) + "a"), "address", code);
    }

    @ParameterizedTest
    @CsvSource({"a, 5", "a, 200", "😀, 5", "😀, 200"})
    void lengthAtTheLimitsIsSaved(String unit, int count) throws Exception {
        String value = unit.repeat(count - 1) + "a";
        assertThat(profile(patchProfile(master(), address(value))).path("address").asText()).isEqualTo(value);
    }

    /** Leyla F-1: NFC is quadratic on combining marks of alternating classes; the raw length is checked before it. */
    @Test
    void hugeRunOfCombiningMarksIsRejectedFast() throws Exception {
        Master m = master();
        String huge = "a" + "\u0301\u0327".repeat(60_000);
        me(m); // warm-up
        assertTimeout(Duration.ofSeconds(2), () -> assertRejected(m, address(huge), "address", "too_long"));
        assertRejected(m, address("Bakı " + " ".repeat(996)), "address", "too_long"); // 1001 raw
        assertThat(profile(patchProfile(m, address("Bakı 1" + " ".repeat(994)))).path("address").asText()).isEqualTo("Bakı 1");
    }

    @Test
    void addressIsNfcAndOneLine() throws Exception {
        Master m = master();
        // Decomposed s + cedilla, NBSP, line breaks, tab, line separator.
        String raw = "\u00a0 Təbriz s\u0327əhəri\r\n\t küç.\u2028\n12  ";
        assertThat(profile(patchProfile(m, address(raw))).path("address").asText()).isEqualTo("Təbriz \u015Fəhəri küç. 12");
        // Length is counted after normalization: 7 chars in, 4 out.
        assertRejected(m, address("  ab  c  "), "address", "too_short");
    }

    @ParameterizedTest
    @ValueSource(strings = {"Nizami\u200B küç", "Nizami\u200D küç", "Nizami\u00AD küç", "Nizami\u202E küç", "Nizami\uFEFF küç",
            "Nizami\u3164 küç", "Nizami\u034F küç", "Nizami\uDB40\uDD00 küç", "Nizami\u0000 küç", "Nizami\u0007 küç", "ww\u200Dw.fake.az"})
    void invisibleAndControlCharactersAreFormat(String value) throws Exception {
        assertRejected(master(), address(value), "address", "format");
    }

    /** Leyla F-5: Zalgo, lone surrogates and values without a letter or digit. */
    @ParameterizedTest
    @ValueSource(strings = {".....", "\u2800\u2800\u2800\u2800\u2800", "😀😀😀😀😀", "№ — ( )"})
    void valueWithoutALetterOrDigitIsFormat(String value) throws Exception {
        assertRejected(master(), address(value), "address", "format");
    }

    @Test
    void zalgoAndLoneSurrogateAreFormat() throws Exception {
        assertRejected(master(), address("Nizami" + "\u0301".repeat(150)), "address", "format");
        String escaped = "{\"address\":\"Nizami \\uD800 12\"}"; // JSON escape: UTF-8 cannot carry a lone surrogate
        MvcResult result = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(master()))
                .contentType(MediaType.APPLICATION_JSON).content(escaped)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(400);
        assertThat(result.getResponse().getContentAsString()).contains("\"field\":\"address\"", "\"code\":\"format\"");
    }

    @Test
    void emojiJoinedWithZeroWidthJoinerIsSaved() throws Exception {
        String value = "👩\u200D🦰 🏠 Gənclik, «A» №5 (2/3)";
        assertThat(profile(patchProfile(master(), address(value))).path("address").asText()).isEqualTo(value);
    }

    /** TECH-64: the emoji rule is shared with client names; blank symbols are not a letter or digit. */
    @ParameterizedTest
    @ValueSource(strings = {"Nizami 5 🙂\u200D↔\uFE0F", "Nizami 5 🏴\uDB40\uDC67\uDB40\uDC62\uDB40\uDC65\uDB40\uDC6E\uDB40\uDC67\uDB40\uDC7F",
            "Nizami 5\uFFFC", "Nizami 5\uD80D\uDC41"})
    void joinedEmojiTagFlagAndBlankNextToTextAreSaved(String value) throws Exception {
        assertThat(profile(patchProfile(master(), address(value))).path("address").asText()).isEqualTo(value);
    }

    @ParameterizedTest
    @ValueSource(strings = {"Nizami 5 🏴\uDB40\uDC75\uDB40\uDC73\uDB40\uDC63\uDB40\uDC61\uDB40\uDC7F", "Nizami 5\uDB40\uDC67\uDB40\uDC62",
            "\uFFFC\uFFFC\uFFFC\uFFFC\uFFFC", "\u303F\u303F\u303F\u303F\u303F", "\uD834\uDD59\uD834\uDD59\uD834\uDD59\uD834\uDD59\uD834\uDD59",
            "\uD80D\uDC41\uD80D\uDC41\uD80D\uDC41\uD80D\uDC41\uD80D\uDC41", "\uD80D\uDC42\uD80D\uDC42\uD80D\uDC42\uD80D\uDC42\uD80D\uDC42"})
    void otherTagsAndOnlyBlankSymbolsAreFormat(String value) throws Exception {
        assertRejected(master(), address(value), "address", "format");
    }

    @ParameterizedTest
    @ValueSource(strings = {"https://fake.az", "ftp://x filial", "www.fake-bank.az filial", "filial WwW.fake.az", "ｗｗｗ．fake.az", "www\uFE0F.fake.az"})
    void linksAreRejected(String value) throws Exception {
        assertRejected(master(), address(value), "address", "pattern");
    }

    /** Leyla F-6: emails, usernames, phone and card numbers (9 or more digits). */
    @ParameterizedTest
    @ValueSource(strings = {"Nizami 5, usta@mail.az", "Instagram ＠usta", "Zəng: (050) 123-45-67", "+994 50 123 45 67",
            "Kart 4169 7388 1234 5678", "050–123–45–67", "０５０ １２３ ４５ ６７", "123456789", "203-205 1010", "5\uFE0F\u20E3 0501234567"})
    void contactsAndNumbersAreRejected(String value) throws Exception {
        assertRejected(master(), address(value), "address", "pattern");
    }

    @ParameterizedTest
    @ValueSource(strings = {"203-205, 1010", "203-205 10", "Nizami 12345678", "AZ1000, Nizami küç. 203/205, mənzil 14, blok 2", "28 May m/st, ev 12 (3)"})
    void ordinaryNumbersAreSaved(String value) throws Exception {
        assertThat(profile(patchProfile(master(), address(value))).path("address").asText()).isEqualTo(value);
    }

    @Test
    void nullEmptyAndBlankClearTheAddressAndAbsentKeepsIt() throws Exception {
        Master m = master();
        for (Object empty : new Object[] {null, "", "   \n "}) {
            profile(patchProfile(m, address(MARKER)));
            assertThat(profile(patchProfile(m, Map.of("bufferMinutes", 0))).path("address").asText()).isEqualTo(MARKER);
            assertThat(profile(patchProfile(m, address(empty))).path("address").isNull()).isTrue();
        }
    }

    @Test
    void wrongTypesAndValuesAreRejectedAndNothingIsSaved() throws Exception {
        Master m = master();
        assertRejected(m, address(12345), "address", "format");
        assertRejected(m, Map.of("addressVisibility", "everyone"), "addressVisibility", "enum");
        assertRejected(m, Map.of("addressVisibility", "PUBLIC"), "addressVisibility", "enum");
        assertRejected(m, Map.of("addressVisibility", true), "addressVisibility", "format");
        assertRejected(m, Map.of("addressVisibility", 1), "addressVisibility", "format");
        Map<String, Object> nullVisibility = new java.util.HashMap<>();
        nullVisibility.put("addressVisibility", null);
        assertRejected(m, nullVisibility, "addressVisibility", "required");
        assertRejected(m, Map.of("address", MARKER, "addressVisibility", "everyone"), "addressVisibility", "enum");
        assertThat(me(m).path("address").isNull()).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"after_booking", "public"})
    void visibilityMatrix(String visibility) throws Exception {
        Master m = master();
        JsonNode saved = profile(patchProfile(m, Map.of("address", MARKER, "addressVisibility", visibility)));
        assertThat(saved.path("address").asText()).isEqualTo(MARKER);
        assertThat(me(m).path("addressVisibility").asText()).isEqualTo(visibility);
        assertThat(me(m).path("address").asText()).isEqualTo(MARKER);
        JsonNode page = publicPage(m);
        if (visibility.equals("public")) {
            assertThat(page.path("address").asText()).isEqualTo(MARKER);
        } else {
            assertThat(page.has("address")).isTrue();
            assertThat(page.path("address").isNull()).isTrue();
        }
        assertThat(created(book(m, body(m, WEDNESDAY_10))).path("master").path("address").asText()).isEqualTo(MARKER);
    }

    /** Leyla F-9: a page without online booking hides the address, as it hides the services. */
    @Test
    void publicAddressIsHiddenWhileOnlineBookingIsOff() throws Exception {
        Master m = master();
        profile(patchProfile(m, Map.of("address", MARKER, "addressVisibility", "public", "bookingEnabled", false)));
        JsonNode page = publicPage(m);
        assertThat(page.path("bookingAvailable").asBoolean()).isFalse();
        assertThat(page.path("address").isNull()).isTrue();
        assertThat(me(m).path("address").asText()).isEqualTo(MARKER);
        profile(patchProfile(m, Map.of("bookingEnabled", true)));
        assertThat(publicPage(m).path("address").asText()).isEqualTo(MARKER);
    }

    @Test
    void visibilityIsKeptWithoutAnAddressAndReadinessDoesNotChange() throws Exception {
        Master m = master();
        String before = mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn()
                .getResponse().getContentAsString();
        assertThat(profile(patchProfile(m, Map.of("addressVisibility", "public"))).path("addressVisibility").asText())
                .isEqualTo("public");
        for (Object value : new Object[] {MARKER, null}) {
            String after = patchProfile(m, address(value)).getResponse().getContentAsString();
            assertThat(JSON.readTree(after).path("bookingReadiness")).isEqualTo(JSON.readTree(before).path("bookingReadiness"));
        }
        assertThat(me(m).path("addressVisibility").asText()).isEqualTo("public");
    }

    @Test
    void replayReturnsTheAddressOfTheFirstResponse() throws Exception {
        for (Object first : new Object[] {MARKER, null}) {
            Master m = master();
            profile(patchProfile(m, address(first)));
            Map<String, Object> body = body(m, WEDNESDAY_10);
            String key = uniqueKey();
            String device = uniqueKey();
            String ip = randomIp();
            JsonNode original = created(book(m.slug(), body, key, device, ip));
            profile(patchProfile(m, address("Yeni ünvan 7")));
            assertThat(created(book(m.slug(), body, key, device, ip))).isEqualTo(original);
        }
    }

    @Test
    void addressIsNotInLogsOrDomainEvents(CapturedOutput output) throws Exception {
        Master m = master();
        profile(patchProfile(m, Map.of("address", MARKER, "addressVisibility", "public", "onboardingCompleted", true)));
        me(m);
        publicPage(m);
        created(book(m, body(m, WEDNESDAY_10)));
        assertRejected(m, address("www." + MARKER), "address", "pattern");
        assertRejected(m, Map.of("addressVisibility", MARKER), "addressVisibility", "enum");

        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ?", m.business())).isPositive();
        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ? AND properties::text LIKE '%Qzxaddrmarker%'",
                m.business())).isZero();
        assertThat(output.getAll()).contains("/v1/me/profile").doesNotContain("Qzxaddrmarker");
    }
}
