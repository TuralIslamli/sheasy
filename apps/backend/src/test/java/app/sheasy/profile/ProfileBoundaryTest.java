package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** QA (Idrak) boundary cases for PROFILE-01 on top of {@link ProfileApiTest}. */
class ProfileBoundaryTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    UUID business;
    String token;

    @BeforeEach
    void master() {
        UUID user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
    }

    MvcResult patchProfile(String body) throws Exception {
        return mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult patchMe(String body) throws Exception {
        return mvc.perform(patch("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    JsonNode ok(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(200);
        return SpecSchemaContract.assertConforms("MeResponse", body);
    }

    /** 400 VALIDATION_ERROR by the ErrorResponse schema, no internals in the body; {@code field} null = any. */
    void assertInvalid(MvcResult result, String field) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(body).doesNotContain("Exception", "jackson", "app.sheasy", "at java.", "\"trace\"");
        if (field != null) {
            List<String> names = new ArrayList<>();
            json.path("details").path("fields").forEach(entry -> names.add(entry.path("field").asText()));
            assertThat(names).as(body).anyMatch(name -> name.equals(field) || name.startsWith(field + "["));
        }
    }

    String storedName() {
        return jdbc.queryForObject("SELECT display_name FROM businesses WHERE id = ?", String.class, business);
    }

    String json(String value) {
        return "{\"displayName\":\"" + value + "\"}";
    }

    // ───────────── displayName ─────────────

    @Test
    void nameOfExactlyTwoCharactersIsAccepted() throws Exception {
        assertThat(ok(patchProfile(json("Ay"))).path("profile").path("displayName").asText()).isEqualTo("Ay");
        assertThat(ok(patchProfile(json("Əl"))).path("profile").path("displayName").asText()).isEqualTo("Əl");
        // Two letters after trimming: the spaces do not count.
        assertThat(ok(patchProfile(json("  Ay  "))).path("profile").path("displayName").asText()).isEqualTo("Ay");
        // One letter padded with spaces is still too short.
        assertInvalid(patchProfile(json("  A  ")), "displayName");
    }

    @Test
    void lengthIsCountedAfterCollapsingSpaces() throws Exception {
        String sixty = "Aynur" + " ".repeat(20) + "a".repeat(54);
        ok(patchProfile(json(sixty)));
        assertThat(storedName()).hasSize(60);
        assertInvalid(patchProfile(json("Aynur " + "a".repeat(55))), "displayName");
    }

    @Test
    void sixtyAzerbaijaniLettersAreAcceptedAndSixtyOneAreNot() throws Exception {
        ok(patchProfile(json("ə".repeat(60))));
        assertThat(storedName()).isEqualTo("ə".repeat(60));
        assertInvalid(patchProfile(json("ş".repeat(61))), "displayName");
    }

    /** Assumption 4: code points, not UTF-16 units; the DB column (varchar(60)) agrees, so no 500. */
    @Test
    void lettersOutsideTheBasicPlaneCountAsOneCharacter() throws Exception {
        String letter = new String(Character.toChars(0x1D400)); // MATHEMATICAL BOLD CAPITAL A, \p{L}
        ok(patchProfile(json(letter.repeat(60))));
        assertThat(storedName().codePointCount(0, storedName().length())).isEqualTo(60);
        assertInvalid(patchProfile(json(letter.repeat(61))), "displayName");
    }

    @ParameterizedTest
    @ValueSource(strings = {"Ayşə Məmmədova", "Ağa Gülçöhrə", "Şəbnəm Ünal-Öztürk", "O'Neil", "M. Əliyeva", "Aynur-Gül",
            "ÇİNGİZ İSMAYILOV", "Анна Ivanova", "Lalə."})
    void azerbaijaniLettersApostropheHyphenAndDotAreAccepted(String name) throws Exception {
        assertThat(ok(patchProfile(json(name))).path("profile").path("displayName").asText()).isEqualTo(name);
        assertThat(storedName()).isEqualTo(name);
    }

    @ParameterizedTest
    @ValueSource(strings = {"'Aynur", ".Aynur", " -Aynur", "Aynur_Gül", "Aynur, Gül", "Aynur 😊", "Ay\\\"nur"})
    void nameMustStartWithALetterAndUseOnlyAllowedPunctuation(String name) throws Exception {
        assertInvalid(patchProfile(json(name)), "displayName");
        assertThat(storedName()).isNull();
    }

    /** Zero-width characters: rejected with the TECH-10 code {@code format} (not silently stored, not a 500), TECH-06. */
    @ParameterizedTest
    @ValueSource(strings = {"Ay​nur", "​Aynur", "Aynur​", "Ay‍nur", "Ay‌nur", "﻿Aynur", "Ay⁠nur"})
    void zeroWidthCharactersAreRejected(String name) throws Exception {
        MvcResult result = patchProfile(json(name));
        assertInvalid(result, "displayName");
        assertThat(result.getResponse().getContentAsString()).contains("\"code\":\"format\"");
        assertThat(storedName()).isNull();
    }

    /** TECH-06: NFD input ({@code s} + U+0327, {@code e} + U+0301) is stored in NFC, not rejected. */
    @Test
    void decomposedLettersAreStoredInNfc() throws Exception {
        assertThat(ok(patchProfile(json("Ays\u0327\u0259 Ce\u0301mile"))).path("profile").path("displayName").asText())
                .isEqualTo("Ayşə Cémile");
        assertThat(storedName()).isEqualTo("Ayşə Cémile");
    }

    /** Idrak (QA) TECH-06: every decomposable AZ letter (ç ğ ö ş ü, İ = I + U+0307) in NFD, lower and upper case. */
    @Test
    void azerbaijaniLettersInNfdAreStoredInNfc() throws Exception {
        String nfd = "C\u0327ig\u0306do\u0308s\u0327u\u0308 I\u0307lahə O\u0308G\u0306U\u0308S\u0327";
        assertThat(ok(patchProfile(json(nfd))).path("profile").path("displayName").asText()).isEqualTo("Çiğdöşü İlahə ÖĞÜŞ");
        assertThat(storedName()).isEqualTo("Çiğdöşü İlahə ÖĞÜŞ");
    }

    /** Idrak (QA) TECH-06: length is counted after NFC: 60 NFD letters (120 chars) pass, 61 are too_long. */
    @Test
    void lengthIsCountedAfterNfc() throws Exception {
        String sixty = "s\u0327".repeat(60);
        assertThat(sixty).hasSize(120);
        ok(patchProfile(json(sixty)));
        assertThat(storedName()).isEqualTo("ş".repeat(60));

        MvcResult tooLong = patchProfile(json("s\u0327".repeat(61)));
        assertInvalid(tooLong, "displayName");
        assertThat(tooLong.getResponse().getContentAsString()).contains("\"code\":\"too_long\"");
        assertThat(storedName()).isEqualTo("ş".repeat(60));

        MvcResult tooShort = patchProfile(json("s\u0327"));
        assertInvalid(tooShort, "displayName");
        assertThat(tooShort.getResponse().getContentAsString()).contains("\"code\":\"too_short\"");
    }

    /** Idrak (QA) TECH-06: a combining mark that has no precomposed form (ə + U+0301) stays a mark: pattern, not 500. */
    @Test
    void combiningMarkWithoutPrecomposedFormIsRejected() throws Exception {
        MvcResult result = patchProfile(json("Lalə\u0301"));
        assertInvalid(result, "displayName");
        assertThat(result.getResponse().getContentAsString()).contains("\"code\":\"pattern\"");
        assertThat(storedName()).isNull();
    }

    /** Idrak (QA) TECH-06: a name of only zero-width characters is format (not cleared, not stored), the old name stays. */
    @ParameterizedTest
    @ValueSource(strings = {"\u200B", "\u200B\u200C\u200D", "\uFEFF", " \u2060 "})
    void nameOfOnlyZeroWidthCharactersIsRejectedNotCleared(String name) throws Exception {
        ok(patchProfile(json("Aynur")));
        MvcResult result = patchProfile(json(name));
        assertInvalid(result, "displayName");
        assertThat(result.getResponse().getContentAsString()).contains("\"code\":\"format\"");
        assertThat(storedName()).isEqualTo("Aynur");
    }

    /** Idrak (QA) TECH-06: zero-width inside a brand token is rejected (format) and does not bypass TECH-17. */
    @ParameterizedTest
    @ValueSource(strings = {"She\u200Basy", "Kapital\u200D Bank", "Bir\u2060Pay"})
    void zeroWidthInsideABrandTokenIsRejected(String name) throws Exception {
        MvcResult result = patchProfile(json(name));
        assertInvalid(result, "displayName");
        assertThat(result.getResponse().getContentAsString()).contains("\"code\":\"format\"");
        assertThat(storedName()).isNull();
    }

    /** Idrak (QA) TECH-06: a brand token written in NFD is reserved after NFC (not let through as pattern-free). */
    @Test
    void brandTokenInNfdIsReserved() throws Exception {
        MvcResult result = patchProfile(json("She\u0301asy"));
        assertInvalid(result, "displayName");
        assertThat(result.getResponse().getContentAsString()).contains("\"code\":\"reserved\"");
        assertThat(storedName()).isNull();
    }

    // ───────────── Cache-Control (Leyla PROFILE-01 p.6, TECH-06) ─────────────

    @Test
    void profileResponsesAreNotStored() throws Exception {
        MvcResult me = mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
        for (MvcResult result : List.of(me, patchMe("{\"locale\":\"ru\"}"), patchProfile(json("Aynur")))) {
            ok(result);
            assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).contains("no-store").doesNotContain("public");
        }
    }

    @Test
    void tabsAndNewlinesInsideTheNameAreCollapsedToOneSpace() throws Exception {
        ok(patchProfile(json("Aynur\\t\\n Məmmədova")));
        assertThat(storedName()).isEqualTo("Aynur Məmmədova");
    }

    // ───────────── contactPhone ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"+994 50 123 45 67", "+994-50-123-45-67", "+994(50)1234567", "994501234567", "+994 501234567",
            "+９９４501234567", "+994٥٠1234567"})
    void phoneWithSeparatorsOrNonAsciiDigitsIsRejected(String phone) throws Exception {
        assertInvalid(patchProfile("{\"contactPhone\":\"" + phone + "\"}"), "contactPhone");
        assertThat(jdbc.queryForObject("SELECT contact_phone FROM businesses WHERE id = ?", String.class, business)).isNull();
    }

    @Test
    void whitespaceOnlyPhoneClearsIt() throws Exception {
        ok(patchProfile("{\"contactPhone\":\"+994501234567\"}"));
        assertThat(ok(patchProfile("{\"contactPhone\":\"   \"}")).path("profile").path("contactPhone").isNull()).isTrue();
    }

    // ───────────── sectors, buffer, locale ─────────────

    @Test
    void emptySectorsAndExactlyTenAreAccepted() throws Exception {
        assertThat(ok(patchProfile("{\"sectors\":[]}")).path("profile").path("sectors").size()).isZero();
        String all = "[\"manicure\",\"hair_cut\",\"hair_color\",\"eyelash\",\"cosmetology\",\"massage\",\"makeup\",\"barber\","
                + "\"tattoo\",\"other\"]";
        assertThat(ok(patchProfile("{\"sectors\":" + all + "}")).path("profile").path("sectors").toString()).isEqualTo(all);
    }

    @Test
    void sectorsMustBeAnArray() throws Exception {
        assertInvalid(patchProfile("{\"sectors\":\"barber\"}"), "sectors");
        assertInvalid(patchProfile("{\"sectors\":{}}"), "sectors");
    }

    @Test
    void bufferBoundariesZeroAndThirtyAreAcceptedNeighboursAreNot() throws Exception {
        assertThat(ok(patchProfile("{\"bufferMinutes\":30}")).path("profile").path("bufferMinutes").asInt()).isEqualTo(30);
        assertThat(ok(patchProfile("{\"bufferMinutes\":0}")).path("profile").path("bufferMinutes").asInt()).isZero();
        for (String value : List.of("-1", "-5", "1", "29", "31", "35", "60")) {
            assertInvalid(patchProfile("{\"bufferMinutes\":" + value + "}"), "bufferMinutes");
        }
        assertThat(jdbc.queryForObject("SELECT buffer_minutes FROM businesses WHERE id = ?", Integer.class, business)).isZero();
    }

    @ParameterizedTest
    @ValueSource(strings = {"RU", "Az", "EN", "ru-RU", "", "rus"})
    void localeOutsideTheLowercaseEnumIsRejected(String locale) throws Exception {
        assertInvalid(patchMe("{\"locale\":\"" + locale + "\"}"), "locale");
        assertThat(jdbc.queryForObject("SELECT locale FROM users u JOIN business_members m ON m.user_id = u.id "
                + "WHERE m.business_id = ?", String.class, business)).isEqualTo("az");
    }

    // ───────────── body shape ─────────────

    @Test
    void unknownPropertiesNextToKnownOnesAreIgnored() throws Exception {
        JsonNode body = ok(patchProfile("{\"displayName\":\"Aynur\",\"phoneNumber\":\"+994501234567\",\"slug\":\"hacked\","
                + "\"subscriptionTier\":\"pro\",\"onboardingCompletedAt\":\"2020-01-01T00:00:00Z\"}"));
        JsonNode profile = body.path("profile");
        assertThat(profile.path("displayName").asText()).isEqualTo("Aynur");
        assertThat(profile.path("slug").asText()).isNotEqualTo("hacked");
        assertThat(profile.path("onboardingCompletedAt").isNull()).isTrue();
        assertThat(profile.path("contactPhone").isNull()).isTrue();
        assertThat(body.path("subscriptionTier").asText()).isEqualTo("free");
        assertThat(body.has("phoneNumber")).isFalse();

        assertThat(ok(patchMe("{\"locale\":\"en\",\"email\":\"other@example.test\"}")).path("email").asText())
                .doesNotContain("other@example.test");
    }

    @ParameterizedTest
    @ValueSource(strings = {"{\"displayName\":", "{\"displayName\":\"Aynur\"", "not json", "[]", "null", "\"Aynur\"",
            "{\"bookingEnabled\":\"yes\"}", "{\"displayName\":\"Aynur\",}", "{\"sectors\":[\"barber\"]}{}"})
    void brokenOrWrongShapeJsonIsAValidationErrorWithoutInternals(String body) throws Exception {
        assertInvalid(patchProfile(body), null);
        assertThat(storedName()).isNull();
    }

    @ParameterizedTest
    @ValueSource(strings = {"{\"locale\":", "[]", "{\"locale\":[\"ru\"]}", "{\"locale\":true}"})
    void brokenJsonOnPatchMeIsAValidationErrorWithoutInternals(String body) throws Exception {
        assertInvalid(patchMe(body), null);
    }

    /**
     * Locale is a string enum in the contract: a number must not be mapped to the enum index (1 → ru). Reproduces QA
     * defect D1: CI run 46830686622 got 200 and locale = ru. Fixed by TECH-05 (FAIL_ON_NUMBERS_FOR_ENUMS, JsonInputConfig).
     */
    @Test
    void numericLocaleIsRejectedNotMappedToAnEnumIndex() throws Exception {
        assertInvalid(patchMe("{\"locale\":1}"), "locale");
        assertInvalid(patchProfile("{\"sectors\":[0]}"), "sectors");
        // TECH-05: no other scalar coercion either
        assertInvalid(patchProfile("{\"bufferMinutes\":\"30\"}"), "bufferMinutes");
        assertInvalid(patchProfile("{\"bufferMinutes\":30.0}"), "bufferMinutes");
        assertInvalid(patchProfile("{\"bookingEnabled\":\"true\"}"), "bookingEnabled");
        assertInvalid(patchProfile("{\"displayName\":12}"), "displayName");
    }

    @Test
    void emptyRequestBodyIsAValidationError() throws Exception {
        assertInvalid(patchProfile(""), null);
    }

    // ───────────── readiness ─────────────

    @Test
    void deactivatingOrDeletingTheOnlyServiceBringsServicesBack() throws Exception {
        UUID service = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active) "
                + "VALUES (?, ?, 'Manikür', 30, 25, true)", service, business);
        JsonNode me = ok(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn());
        assertThat(me.path("bookingReadiness").path("missing").toString()).doesNotContain("services");

        jdbc.update("UPDATE services SET is_active = false WHERE id = ?", service);
        me = ok(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn());
        assertThat(me.path("bookingReadiness").path("missing").toString()).contains("\"services\"");

        jdbc.update("UPDATE services SET is_active = true, deleted_at = now() WHERE id = ?", service);
        me = ok(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn());
        assertThat(me.path("bookingReadiness").path("missing").toString()).contains("\"services\"");
    }

    @Test
    void emptyWeekThroughTheScheduleEndpointMeansWorkingHoursMissing() throws Exception {
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put("/v1/me/working-hours")
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token).contentType(MediaType.APPLICATION_JSON)
                .content("{\"days\":[{\"weekday\":1,\"isWorking\":true,\"start\":\"10:00\",\"end\":\"19:00\",\"breaks\":[]},"
                        + "{\"weekday\":2,\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}]}"))
                .andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.status().isOk());
        JsonNode me = ok(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn());
        assertThat(me.path("bookingReadiness").path("missing").toString()).doesNotContain("working_hours");

        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put("/v1/me/working-hours")
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token).contentType(MediaType.APPLICATION_JSON)
                .content("{\"days\":[{\"weekday\":2,\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}]}"))
                .andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.status().isOk());
        me = ok(mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn());
        assertThat(me.path("bookingReadiness").path("missing").toString()).contains("\"working_hours\"");
    }

    @Test
    void userWithoutBusinessIsUnauthorized() throws Exception {
        String lonely = jwtService.issueAccessToken(createUser());
        MvcResult result = mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + lonely)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(401);
        assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                .isEqualTo("UNAUTHORIZED");
    }
}
