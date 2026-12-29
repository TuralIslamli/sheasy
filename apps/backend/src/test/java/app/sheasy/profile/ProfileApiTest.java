package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MvcResult;

/** PROFILE-01 acceptance criteria for {@code GET /v1/me}, {@code PATCH /v1/me}, {@code PATCH /v1/me/profile}. */
@TestPropertySource(properties = "sheasy.web-domain=booking.example.test")
class ProfileApiTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Value("${sheasy.web-domain}")
    String webDomain;

    UUID user;
    UUID business;
    String token;

    @BeforeEach
    void master() {
        user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
    }

    // ───────────── helpers ─────────────

    MvcResult getMe(String bearer) throws Exception {
        return mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    MvcResult patchProfile(String body) throws Exception {
        return patchProfile(token, body);
    }

    MvcResult patchProfile(String bearer, String body) throws Exception {
        return mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult patchMe(String body) throws Exception {
        return mvc.perform(patch("/v1/me").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    /** 200 and a body that conforms to the {@code MeResponse} schema of the spec. */
    JsonNode ok(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(200);
        return SpecSchemaContract.assertConforms("MeResponse", body);
    }

    JsonNode me() throws Exception {
        return ok(getMe(token));
    }

    /** 400 {@code VALIDATION_ERROR} whose {@code details.fields} contain {@code field} (empty: no field required). */
    void assertInvalid(MvcResult result, String field) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        if (field != null) {
            List<String> names = new ArrayList<>();
            json.path("details").path("fields").forEach(entry -> names.add(entry.path("field").asText()));
            assertThat(names).as(body).anyMatch(name -> name.equals(field) || name.startsWith(field + "["));
        }
    }

    static List<String> missing(JsonNode me) {
        List<String> missing = new ArrayList<>();
        me.path("bookingReadiness").path("missing").forEach(item -> missing.add(item.asText()));
        return missing;
    }

    void addService(UUID businessId, boolean active, boolean deleted) {
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, deleted_at) "
                        + "VALUES (?, ?, ?, 30, 25, ?, " + (deleted ? "now()" : "NULL") + ")",
                UUID.randomUUID(), businessId, "Service " + UUID.randomUUID(), active);
    }

    void addWorkingDay(UUID businessId) {
        jdbc.update("INSERT INTO working_days (business_id, weekday, start_time, end_time) VALUES (?, 1, TIME '10:00', TIME '19:00')",
                businessId);
    }

    /** Everything except the contact phone: name, service, working hours. */
    void meetAllPrerequisitesExceptPhone() throws Exception {
        ok(patchProfile("{\"displayName\":\"Aynur Məmmədova\"}"));
        addService(business, true, false);
        addWorkingDay(business);
    }

    int onboardingEvents() {
        return jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'onboarding.completed'",
                Integer.class, business);
    }

    // ───────────── Validation ─────────────

    @ParameterizedTest
    @ValueSource(strings = {"A", "Aynur 2", "Aynur@", "1Aynur", "-Aynur"})
    void invalidDisplayNameIsRejected(String name) throws Exception {
        assertInvalid(patchProfile("{\"displayName\":\"" + name + "\"}"), "displayName");
    }

    @Test
    void displayNameLongerThan60IsRejected() throws Exception {
        assertInvalid(patchProfile("{\"displayName\":\"" + "a".repeat(61) + "\"}"), "displayName");
        ok(patchProfile("{\"displayName\":\"" + "a".repeat(60) + "\"}"));
    }

    // TECH-17: brand tokens of the slug rule in the public name.
    @ParameterizedTest
    @ValueSource(strings = {"Kapital Bank", "Sheasy Support", "Bir Bank", "BirPay", "Kapital Banka", "S.h.e.a.s.y", "Шеасы",
            "Sheаsy Nails", "KAPİTAL BANK"})
    void displayNameWithABrandTokenIsReservedAndNothingIsSaved(String name) throws Exception {
        ok(patchProfile("{\"displayName\":\"Aynur\"}"));
        MvcResult result = patchProfile("{\"displayName\":\"" + name + "\",\"bufferMinutes\":15}");
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(json.path("details").path("fields").toString()).isEqualTo("[{\"field\":\"displayName\",\"code\":\"reserved\"}]");
        assertThat(body).doesNotContain(name);
        JsonNode business = me().path("profile");
        assertThat(business.path("displayName").asText()).isEqualTo("Aynur");
        assertThat(business.path("bufferMinutes").asInt()).isNotEqualTo(15);
    }

    @ParameterizedTest
    @ValueSource(strings = {"Lash Easy", "Polish Easy", "Ayshe Asya", "Sabir Bank", "Kebir Bank", "Sabir Payizova", "Kapital"})
    void namesThatOnlyLookLikeABrandAreAllowed(String name) throws Exception {
        assertThat(ok(patchProfile("{\"displayName\":\"" + name + "\"}")).path("profile").path("displayName").asText()).isEqualTo(name);
    }

    @Test
    void existingNameWithABrandTokenIsKeptAndOtherFieldsCanChange() throws Exception {
        jdbc.update("UPDATE businesses SET display_name = 'Sheasy Support' WHERE id = ?", business);
        JsonNode updated = ok(patchProfile("{\"bufferMinutes\":15}")).path("profile");
        assertThat(updated.path("displayName").asText()).isEqualTo("Sheasy Support");
        assertThat(updated.path("bufferMinutes").asInt()).isEqualTo(15);
        assertInvalid(patchProfile("{\"displayName\":\"Sheasy Support\"}"), "displayName");
    }

    @ParameterizedTest
    @ValueSource(strings = {"+99450123456", "0501234567", "+9945012345678", "+994 50 123 45 67", "+99450123456a"})
    void invalidContactPhoneIsRejected(String phone) throws Exception {
        assertInvalid(patchProfile("{\"contactPhone\":\"" + phone + "\"}"), "contactPhone");
    }

    @Test
    void duplicateOrUnknownSectorsAreRejected() throws Exception {
        assertInvalid(patchProfile("{\"sectors\":[\"barber\",\"barber\"]}"), "sectors");
        assertInvalid(patchProfile("{\"sectors\":[\"chef\"]}"), "sectors");
        assertInvalid(patchProfile("{\"sectors\":[\"Barber\"]}"), "sectors");
    }

    /** Leyla/Rufat PROFILE-03 lesson: a null list element is a 400, not a 500. */
    @Test
    void nullSectorElementIsRejectedNotServerError() throws Exception {
        assertInvalid(patchProfile("{\"sectors\":[null]}"), "sectors");
        assertInvalid(patchProfile("{\"sectors\":[\"barber\",null]}"), "sectors");
    }

    @Test
    void moreThanThirteenSectorsAreRejected() throws Exception {
        assertInvalid(patchProfile("{\"sectors\":[\"manicure\",\"hair_cut\",\"hair_color\",\"eyelash\",\"cosmetology\","
                + "\"massage\",\"makeup\",\"barber\",\"tattoo\",\"fitness\",\"yoga\",\"pilates\",\"other\",\"other\"]}"), "sectors");
        ok(patchProfile("{\"sectors\":[\"manicure\",\"hair_cut\",\"hair_color\",\"eyelash\",\"cosmetology\","
                + "\"massage\",\"makeup\",\"barber\",\"tattoo\",\"fitness\",\"yoga\",\"pilates\",\"other\"]}"));
    }

    /** FB-09: fitness, yoga, pilates are sectors; duplicates and wrong case of them are still rejected. */
    @Test
    void fitnessYogaPilatesSectorsAreAccepted() throws Exception {
        ok(patchProfile("{\"sectors\":[\"fitness\",\"yoga\",\"pilates\"]}"));
        assertThat(me().path("profile").path("sectors").toString()).isEqualTo("[\"fitness\",\"yoga\",\"pilates\"]");
        assertInvalid(patchProfile("{\"sectors\":[\"yoga\",\"yoga\"]}"), "sectors");
        assertInvalid(patchProfile("{\"sectors\":[\"Pilates\"]}"), "sectors");
        assertInvalid(patchProfile("{\"sectors\":[\"trainer\"]}"), "sectors");
    }

    @Test
    void bufferMinutesOutsideTheAllowedSetIsRejected() throws Exception {
        assertInvalid(patchProfile("{\"bufferMinutes\":7}"), "bufferMinutes");
        assertInvalid(patchProfile("{\"bufferMinutes\":\"x\"}"), "bufferMinutes");
        for (int minutes : new int[] {0, 5, 10, 15, 20, 30}) {
            JsonNode body = ok(patchProfile("{\"bufferMinutes\":" + minutes + "}"));
            assertThat(body.path("profile").path("bufferMinutes").asInt()).isEqualTo(minutes);
        }
    }

    @Test
    void onboardingCompletedFalseIsRejected() throws Exception {
        assertInvalid(patchProfile("{\"onboardingCompleted\":false}"), "onboardingCompleted");
        assertThat(onboardingEvents()).isZero();
    }

    @Test
    void typographicApostropheInDisplayNameIsStoredAsAscii() throws Exception {
        ok(patchProfile("{\"displayName\":\"G\u00fcl\u02BCnar\"}"));

        assertThat(me().path("profile").path("displayName").asText()).isEqualTo("G\u00fcl'nar");
    }

    @Test
    void invalidRequestChangesNothing() throws Exception {
        ok(patchProfile("{\"displayName\":\"Aynur\",\"bufferMinutes\":10}"));
        assertInvalid(patchProfile("{\"displayName\":\"Leyla\",\"contactPhone\":\"0501234567\",\"bufferMinutes\":15}"), "contactPhone");
        JsonNode profile = me().path("profile");
        assertThat(profile.path("displayName").asText()).isEqualTo("Aynur");
        assertThat(profile.path("bufferMinutes").asInt()).isEqualTo(10);
    }

    @Test
    void localeOutsideTheAllowedSetIsRejected() throws Exception {
        assertInvalid(patchMe("{\"locale\":\"de\"}"), "locale");
        assertInvalid(patchMe("{\"locale\":null}"), "locale");
    }

    // ───────────── Core logic ─────────────

    @Test
    void displayNameIsTrimmedAndInnerSpacesCollapsed() throws Exception {
        ok(patchProfile("{\"displayName\":\"  Aynur   Məmmədova \"}"));
        assertThat(me().path("profile").path("displayName").asText()).isEqualTo("Aynur Məmmədova");
    }

    @Test
    void nonBreakingSpacesAroundTheNameAreRemoved() throws Exception {
        ok(patchProfile("{\"displayName\":\"\u00a0Aynur\u00a0\"}"));
        assertThat(me().path("profile").path("displayName").asText()).isEqualTo("Aynur");
        ok(patchProfile("{\"displayName\":\"\u202fAynur\u2007\"}"));
        assertThat(jdbc.queryForObject("SELECT display_name FROM businesses WHERE id = ?", String.class, business)).isEqualTo("Aynur");
    }

    @Test
    void emptyOrNullDisplayNameClearsTheName() throws Exception {
        ok(patchProfile("{\"displayName\":\"Aynur\"}"));
        assertThat(ok(patchProfile("{\"displayName\":\"\"}")).path("profile").path("displayName").isNull()).isTrue();
        ok(patchProfile("{\"displayName\":\"Aynur\"}"));
        assertThat(ok(patchProfile("{\"displayName\":null}")).path("profile").path("displayName").isNull()).isTrue();
        assertThat(ok(patchProfile("{\"displayName\":\"   \"}")).path("profile").path("displayName").isNull()).isTrue();
        assertThat(jdbc.queryForObject("SELECT display_name FROM businesses WHERE id = ?", String.class, business)).isNull();
    }

    @Test
    void newMasterHasNothingReadyAndMissingItemsInFixedOrder() throws Exception {
        JsonNode body = me();
        assertThat(body.path("bookingReadiness").path("ready").asBoolean()).isFalse();
        assertThat(missing(body)).containsExactly("display_name", "contact_phone", "services", "working_hours");
        assertThat(body.path("profile").path("displayName").isNull()).isTrue();
        assertThat(body.path("profile").path("contactPhone").isNull()).isTrue();
        assertThat(body.path("profile").path("onboardingCompletedAt").isNull()).isTrue();
        assertThat(body.path("profile").path("sectors").size()).isZero();
        assertThat(body.path("profile").path("bookingEnabled").asBoolean()).isTrue();
        assertThat(body.path("profile").path("bufferMinutes").asInt()).isZero();
        assertThat(body.path("profile").path("timezone").asText()).isEqualTo("Asia/Baku");
        assertThat(body.path("subscriptionTier").asText()).isEqualTo("free");
        assertThat(body.path("locale").asText()).isEqualTo("az");
        assertThat(body.path("id").asText()).isEqualTo(user.toString());
        assertThat(body.path("emailIsPrivateRelay").asBoolean()).isFalse();
    }

    @Test
    void landlineContactPhoneIsAcceptedAndEmptyClearsIt() throws Exception {
        assertThat(ok(patchProfile("{\"contactPhone\":\"+994121234567\"}")).path("profile").path("contactPhone").asText())
                .isEqualTo("+994121234567");
        assertThat(me().path("profile").path("contactPhone").asText()).isEqualTo("+994121234567");
        assertThat(ok(patchProfile("{\"contactPhone\":\" +994501234567 \"}")).path("profile").path("contactPhone").asText())
                .isEqualTo("+994501234567");
        assertThat(ok(patchProfile("{\"contactPhone\":\"\"}")).path("profile").path("contactPhone").isNull()).isTrue();
        ok(patchProfile("{\"contactPhone\":\"+994501234567\"}"));
        assertThat(ok(patchProfile("{\"contactPhone\":null}")).path("profile").path("contactPhone").isNull()).isTrue();
    }

    @Test
    void sectorsReplaceTheWholeSetAndEmptyClearsIt() throws Exception {
        ok(patchProfile("{\"sectors\":[\"barber\",\"hair_cut\"]}"));
        assertThat(me().path("profile").path("sectors").toString()).isEqualTo("[\"barber\",\"hair_cut\"]");
        ok(patchProfile("{\"sectors\":[\"massage\"]}"));
        assertThat(me().path("profile").path("sectors").toString()).isEqualTo("[\"massage\"]");
        ok(patchProfile("{\"sectors\":[]}"));
        assertThat(me().path("profile").path("sectors").size()).isZero();
    }

    @Test
    void absentFieldsAreUnchanged() throws Exception {
        ok(patchProfile("{\"displayName\":\"Aynur\",\"contactPhone\":\"+994501234567\",\"sectors\":[\"barber\"],"
                + "\"bookingEnabled\":false,\"bufferMinutes\":15}"));
        ok(patchProfile("{\"bufferMinutes\":5}"));
        JsonNode profile = me().path("profile");
        assertThat(profile.path("displayName").asText()).isEqualTo("Aynur");
        assertThat(profile.path("contactPhone").asText()).isEqualTo("+994501234567");
        assertThat(profile.path("sectors").toString()).isEqualTo("[\"barber\"]");
        assertThat(profile.path("bookingEnabled").asBoolean()).isFalse();
        assertThat(profile.path("bufferMinutes").asInt()).isEqualTo(5);
    }

    @Test
    void allPrerequisitesExceptPhoneLeaveOnlyContactPhone() throws Exception {
        meetAllPrerequisitesExceptPhone();
        JsonNode body = me();
        assertThat(missing(body)).containsExactly("contact_phone");
        assertThat(body.path("bookingReadiness").path("ready").asBoolean()).isFalse();
    }

    @Test
    void allPrerequisitesMetMeansReady() throws Exception {
        meetAllPrerequisitesExceptPhone();
        JsonNode body = ok(patchProfile("{\"contactPhone\":\"+994501234567\"}"));
        assertThat(body.path("bookingReadiness").path("ready").asBoolean()).isTrue();
        assertThat(missing(body)).isEmpty();
    }

    @Test
    void bookingDisabledIsTheOnlyMissingItemWhenEverythingElseIsMet() throws Exception {
        meetAllPrerequisitesExceptPhone();
        ok(patchProfile("{\"contactPhone\":\"+994501234567\"}"));
        JsonNode body = ok(patchProfile("{\"bookingEnabled\":false}"));
        assertThat(missing(body)).containsExactly("booking_disabled");
        assertThat(body.path("bookingReadiness").path("ready").asBoolean()).isFalse();
        assertThat(missing(ok(patchProfile("{\"bookingEnabled\":true}")))).isEmpty();
    }

    @Test
    void inactiveOrDeletedServicesDoNotCount() throws Exception {
        addService(business, false, false);
        addService(business, true, true);
        assertThat(missing(me())).contains("services");
        addService(business, true, false);
        assertThat(missing(me())).doesNotContain("services");
    }

    @Test
    void servicesOfAnotherBusinessDoNotCount() throws Exception {
        UUID other = createBusiness(createUser());
        addService(other, true, false);
        addWorkingDay(other);
        assertThat(missing(me())).contains("services", "working_hours");
    }

    @Test
    void dayOffCoveringTheOnlyWorkingWeekdayDoesNotAffectReadiness() throws Exception {
        addWorkingDay(business);
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (?, ?, current_date - 3, current_date + 3)",
                UUID.randomUUID(), business);
        assertThat(missing(me())).doesNotContain("working_hours");
    }

    @Test
    void linkedGoogleIdentityIsListedAfterEmailAndThereIsNoPhoneNumber() throws Exception {
        assertThat(me().path("signInMethods").toString()).isEqualTo("[\"email\"]");
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'google', ?)",
                UUID.randomUUID(), user, "google-" + UUID.randomUUID());
        JsonNode body = me();
        assertThat(body.path("signInMethods").toString()).isEqualTo("[\"email\",\"google\"]");
        assertThat(body.has("phoneNumber")).isFalse();
        jdbc.update("INSERT INTO auth_identities (id, user_id, provider, provider_subject) VALUES (?, ?, 'apple', ?)",
                UUID.randomUUID(), user, "apple-" + UUID.randomUUID());
        assertThat(me().path("signInMethods").toString()).isEqualTo("[\"email\",\"google\",\"apple\"]");
    }

    @Test
    void applePrivateRelayEmailIsReported() throws Exception {
        jdbc.update("UPDATE users SET email = ?, email_is_private_relay = true WHERE id = ?", "abc123@privaterelay.appleid.com", user);
        JsonNode body = me();
        assertThat(body.path("emailIsPrivateRelay").asBoolean()).isTrue();
        assertThat(body.path("email").asText()).isEqualTo("abc123@privaterelay.appleid.com");
    }

    @Test
    void firstOnboardingCompletedWritesOneEventAndSetsTheTimestamp() throws Exception {
        assertThat(onboardingEvents()).isZero();
        JsonNode first = ok(patchProfile("{\"onboardingCompleted\":true}"));
        assertThat(first.path("profile").path("onboardingCompletedAt").isNull()).isFalse();
        assertThat(onboardingEvents()).isEqualTo(1);
        JsonNode event = jdbc.queryForObject("SELECT properties::text FROM domain_events WHERE business_id = ? "
                + "AND event_type = 'onboarding.completed'", (rs, row) -> {
            try {
                return new com.fasterxml.jackson.databind.ObjectMapper().readTree(rs.getString(1));
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        }, business);
        assertThat(event.isEmpty()).isTrue();

        clock.advance(Duration.ofMinutes(5));
        ok(patchProfile("{\"onboardingCompleted\":true}"));
        assertThat(onboardingEvents()).isEqualTo(1);
    }

    @Test
    void secondOnboardingCompletedKeepsTheFirstTimestamp() throws Exception {
        String first = ok(patchProfile("{\"onboardingCompleted\":true}")).path("profile").path("onboardingCompletedAt").asText();
        clock.advance(Duration.ofMinutes(5));
        String second = ok(patchProfile("{\"onboardingCompleted\":true}")).path("profile").path("onboardingCompletedAt").asText();
        assertThat(second).isEqualTo(first);
        assertThat(me().path("profile").path("onboardingCompletedAt").asText()).isEqualTo(first);
    }

    @Test
    void onboardingCompletedTogetherWithOtherFieldsStillWritesOneEvent() throws Exception {
        ok(patchProfile("{\"displayName\":\"Aynur\",\"onboardingCompleted\":true}"));
        assertThat(onboardingEvents()).isEqualTo(1);
    }

    @Test
    void localeChangeIsVisibleInGetMe() throws Exception {
        JsonNode updated = ok(patchMe("{\"locale\":\"ru\"}"));
        assertThat(updated.path("locale").asText()).isEqualTo("ru");
        assertThat(me().path("locale").asText()).isEqualTo("ru");
        assertThat(jdbc.queryForObject("SELECT locale FROM users WHERE id = ?", String.class, user)).isEqualTo("ru");
    }

    @Test
    void publicUrlUsesTheConfiguredWebDomain() throws Exception {
        assertThat(webDomain).isEqualTo("booking.example.test");
        JsonNode profile = me().path("profile");
        assertThat(profile.path("publicUrl").asText()).isEqualTo("https://booking.example.test/" + profile.path("slug").asText());
        assertThat(profile.path("slugCustomized").asBoolean()).isFalse();
    }

    // ───────────── Error handling ─────────────

    @Test
    void emptyBodyIsRejected() throws Exception {
        assertInvalid(patchProfile("{}"), null);
        assertInvalid(patchMe("{}"), null);
    }

    @Test
    void bodyWithOnlyUnknownPropertiesIsRejectedAsEmpty() throws Exception {
        assertInvalid(patchProfile("{\"phoneNumber\":\"+994501234567\"}"), null);
    }

    @Test
    void explicitNullOfANonNullablePropertyIsRejected() throws Exception {
        assertInvalid(patchProfile("{\"sectors\":null}"), "sectors");
        assertInvalid(patchProfile("{\"bookingEnabled\":null}"), "bookingEnabled");
        assertInvalid(patchProfile("{\"bufferMinutes\":null}"), "bufferMinutes");
        assertInvalid(patchProfile("{\"onboardingCompleted\":null}"), "onboardingCompleted");
    }

    @Test
    void malformedJsonIsAValidationError() throws Exception {
        assertInvalid(patchProfile("{\"displayName\":"), null);
    }

    @Test
    void withoutBearerIsUnauthorized() throws Exception {
        for (MvcResult result : List.of(
                mvc.perform(get("/v1/me")).andReturn(),
                mvc.perform(patch("/v1/me").contentType(MediaType.APPLICATION_JSON).content("{\"locale\":\"ru\"}")).andReturn(),
                mvc.perform(patch("/v1/me/profile").contentType(MediaType.APPLICATION_JSON).content("{\"bufferMinutes\":5}")).andReturn())) {
            assertThat(result.getResponse().getStatus()).isEqualTo(401);
            assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                    .isEqualTo("UNAUTHORIZED");
        }
        assertThat(jdbc.queryForObject("SELECT buffer_minutes FROM businesses WHERE id = ?", Integer.class, business)).isZero();
    }

    // ───────────── BOOK-03: onlineBookingCount (D-95) ─────────────

    void addAppointment(UUID businessId, String source, String status) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Leyla')", client, businessId);
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, starts_at, "
                        + "ends_at, status, source) VALUES (?, ?, ?, 'Manikür', 60, 0, now(), now() + interval '60 minutes', ?, ?)",
                UUID.randomUUID(), businessId, client, status, source);
    }

    @Test
    void onlineBookingCountIsZeroForANewMaster() throws Exception {
        assertThat(me().path("profile").path("onlineBookingCount").asLong()).isZero();
    }

    @Test
    void onlineBookingCountCountsOnlyOwnOnlineAppointmentsOfAnyStatus() throws Exception {
        UUID otherBusiness = createBusiness(createUser());
        addAppointment(business, "manual", "scheduled");
        addAppointment(business, "online", "scheduled");
        addAppointment(business, "online", "cancelled");
        addAppointment(otherBusiness, "online", "scheduled");

        assertThat(me().path("profile").path("onlineBookingCount").asLong()).isEqualTo(2);
        assertThat(ok(patchProfile("{\"bufferMinutes\":5}")).path("profile").path("onlineBookingCount").asLong()).isEqualTo(2);
    }

    // ───────────── Security ─────────────

    @Test
    void aMasterOnlyReadsAndChangesHisOwnProfile() throws Exception {
        UUID otherUser = createUser();
        UUID otherBusiness = createBusiness(otherUser);
        String otherToken = jwtService.issueAccessToken(otherUser);

        ok(patchProfile("{\"displayName\":\"Aynur\",\"contactPhone\":\"+994501234567\",\"bufferMinutes\":15,\"onboardingCompleted\":true}"));
        JsonNode other = ok(getMe(otherToken));
        assertThat(other.path("id").asText()).isEqualTo(otherUser.toString());
        assertThat(other.path("profile").path("displayName").isNull()).isTrue();
        assertThat(other.path("profile").path("contactPhone").isNull()).isTrue();
        assertThat(other.path("profile").path("bufferMinutes").asInt()).isZero();
        assertThat(other.path("profile").path("onboardingCompletedAt").isNull()).isTrue();

        ok(patchProfile(otherToken, "{\"displayName\":\"Leyla\"}"));
        assertThat(me().path("profile").path("displayName").asText()).isEqualTo("Aynur");
        assertThat(jdbc.queryForObject("SELECT display_name FROM businesses WHERE id = ?", String.class, otherBusiness))
                .isEqualTo("Leyla");
    }
}
