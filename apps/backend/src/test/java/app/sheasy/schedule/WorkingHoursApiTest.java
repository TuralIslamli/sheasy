package app.sheasy.schedule;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** PROFILE-03 acceptance criteria for {@code GET/PUT /v1/me/working-hours}. */
class WorkingHoursApiTest extends IntegrationTest {

    private static final String URL = "/v1/me/working-hours";
    private static final String DAY_OFF = "{\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}";

    @Autowired
    JwtService jwtService;

    @Autowired
    ScheduleService scheduleService;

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

    /** {@code {"weekday":w, "isWorking":true, "start":..., "end":..., "breaks":[...]}} */
    static String day(int weekday, String start, String end, String... breaks) {
        return "{\"weekday\":" + weekday + ",\"isWorking\":true,\"start\":" + quote(start) + ",\"end\":" + quote(end)
                + ",\"breaks\":[" + String.join(",", breaks) + "]}";
    }

    static String dayOff(int weekday) {
        return "{\"weekday\":" + weekday + "," + DAY_OFF.substring(1);
    }

    static String pause(String start, String end) {
        return "{\"start\":" + quote(start) + ",\"end\":" + quote(end) + "}";
    }

    static String week(String... days) {
        return "{\"days\":[" + String.join(",", days) + "]}";
    }

    private static String quote(String value) {
        return value == null ? "null" : "\"" + value + "\"";
    }

    MvcResult save(String body) throws Exception {
        return save(token, body);
    }

    MvcResult save(String bearer, String body) throws Exception {
        return mvc.perform(put(URL).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    MvcResult getWeek(String bearer) throws Exception {
        return mvc.perform(get(URL).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    /** 200 and a body that conforms to the {@code WorkingHours} schema of the spec. */
    JsonNode ok(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(200);
        return SpecSchemaContract.assertConforms("WorkingHours", body);
    }

    JsonNode error(MvcResult result, String code) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo(code);
        return json;
    }

    void assertInvalid(MvcResult result, String reason, int weekday, Integer breakIndex) throws Exception {
        JsonNode details = error(result, "WORKING_HOURS_INVALID").path("details");
        assertThat(details.path("reason").asText()).isEqualTo(reason);
        assertThat(details.path("weekday").asInt()).isEqualTo(weekday);
        if (breakIndex == null) {
            assertThat(details.has("breakIndex")).as("no breakIndex").isFalse();
        } else {
            assertThat(details.path("breakIndex").asInt()).isEqualTo(breakIndex);
        }
    }

    void assertValidationField(MvcResult result, String field) throws Exception {
        JsonNode fields = error(result, "VALIDATION_ERROR").path("details").path("fields");
        List<String> names = new ArrayList<>();
        fields.forEach(entry -> names.add(entry.path("field").asText()));
        assertThat(names).contains(field);
    }

    private int storedBreaks(UUID businessId) {
        return jdbc.queryForObject("SELECT count(*) FROM working_breaks WHERE business_id = ?", Integer.class, businessId);
    }

    private int storedDays(UUID businessId) {
        return jdbc.queryForObject("SELECT count(*) FROM working_days WHERE business_id = ?", Integer.class, businessId);
    }

    // ───────────── Validation ─────────────

    @Test
    void startNotOnTheQuarterHourGridIsRejected() throws Exception {
        assertInvalid(save(week(day(1, "10:10", "19:00"))), "not_on_grid", 1, null);
        assertInvalid(save(week(day(3, "10:00", "19:05"))), "not_on_grid", 3, null);
    }

    @Test
    void timeThatIsNotAClockTimeIsAValidationError() throws Exception {
        assertValidationField(save(week(day(1, "25:00", "19:00"))), "days[0].start");
        assertValidationField(save(week(day(1, "10:00", "9:00"))), "days[0].end");
        assertValidationField(save(week(day(1, "10:00", "19:00", pause("13:60", "14:00")))), "days[0].breaks[0].start");
    }

    @Test
    void startAfterEndIsRejected() throws Exception {
        assertInvalid(save(week(day(2, "19:00", "10:00"))), "start_not_before_end", 2, null);
        assertInvalid(save(week(day(2, "10:00", "10:00"))), "start_not_before_end", 2, null);
    }

    @Test
    void endMustNotBeLaterThan2345() throws Exception {
        assertValidationField(save(week(day(1, "10:00", "24:00"))), "days[0].end");
        assertInvalid(save(week(day(1, "10:00", "23:50"))), "not_on_grid", 1, null);

        JsonNode saved = ok(save(week(day(1, "10:00", "23:45"))));
        assertThat(saved.path("days").get(0).path("end").asText()).isEqualTo("23:45");
    }

    @Test
    void duplicateWeekdayIsRejected() throws Exception {
        assertInvalid(save(week(day(1, "10:00", "19:00"), day(1, "11:00", "18:00"))), "duplicate_weekday", 1, null);
        assertInvalid(save(week(day(4, "10:00", "19:00"), dayOff(5), dayOff(4))), "duplicate_weekday", 4, null);
    }

    @Test
    void workingDayNeedsStartAndEnd() throws Exception {
        assertInvalid(save(week(day(1, null, "19:00"))), "hours_required", 1, null);
        assertInvalid(save(week(day(1, "10:00", null))), "hours_required", 1, null);
    }

    @Test
    void dayOffMustHaveNoTimesAndNoBreaks() throws Exception {
        assertInvalid(save(week("{\"weekday\":6,\"isWorking\":false,\"start\":\"10:00\",\"end\":null,\"breaks\":[]}")),
                "hours_on_day_off", 6, null);
        assertInvalid(save(week("{\"weekday\":6,\"isWorking\":false,\"start\":null,\"end\":\"19:00\",\"breaks\":[]}")),
                "hours_on_day_off", 6, null);
        assertInvalid(save(week("{\"weekday\":6,\"isWorking\":false,\"start\":null,\"end\":null,"
                + "\"breaks\":[{\"start\":\"13:00\",\"end\":\"14:00\"}]}")), "hours_on_day_off", 6, null);
    }

    @Test
    void fourBreaksAreTooMany() throws Exception {
        assertInvalid(save(week(day(1, "09:00", "20:00", pause("10:00", "10:15"), pause("11:00", "11:15"),
                pause("12:00", "12:15"), pause("13:00", "13:15")))), "too_many_breaks", 1, null);
        // three are allowed
        ok(save(week(day(1, "09:00", "20:00", pause("10:00", "10:15"), pause("11:00", "11:15"), pause("12:00", "12:15")))));
    }

    @ParameterizedTest
    @CsvSource({"10:00,11:00", "18:00,19:00", "09:00,10:30", "18:30,19:30", "10:00,19:00"})
    void breakMustBeStrictlyInsideTheWorkingPeriod(String start, String end) throws Exception {
        assertInvalid(save(week(day(1, "10:00", "19:00", pause(start, end)))), "break_outside_hours", 1, 0);
    }

    @Test
    void breakOutsideHoursReportsTheSortedIndex() throws Exception {
        assertInvalid(save(week(day(2, "10:00", "19:00", pause("18:30", "19:30"), pause("12:00", "12:30")))),
                "break_outside_hours", 2, 1);
    }

    @Test
    void overlappingBreaksAreRejected() throws Exception {
        assertInvalid(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00"), pause("13:30", "15:00")))),
                "break_overlap", 1, 1);
        // the second break in the request is the earlier one: index is after sorting
        assertInvalid(save(week(day(1, "10:00", "19:00", pause("13:30", "15:00"), pause("13:00", "14:00")))),
                "break_overlap", 1, 1);
        // equal starts
        assertInvalid(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00"), pause("13:00", "13:30")))),
                "break_overlap", 1, 1);
    }

    @Test
    void breakStartMustBeBeforeEnd() throws Exception {
        assertInvalid(save(week(day(1, "10:00", "19:00", pause("14:00", "13:00")))), "break_start_not_before_end", 1, 0);
        assertInvalid(save(week(day(1, "10:00", "19:00", pause("14:00", "14:00")))), "break_start_not_before_end", 1, 0);
    }

    @Test
    void breakNotOnTheGridIsRejectedWithItsIndex() throws Exception {
        assertInvalid(save(week(day(5, "10:00", "19:00", pause("12:00", "12:30"), pause("13:10", "14:00")))),
                "not_on_grid", 5, 1);
    }

    @ParameterizedTest
    @CsvSource({"0", "8", "-1"})
    void weekdayOutsideOneToSevenIsAValidationError(int weekday) throws Exception {
        assertValidationField(save(week(day(weekday, "10:00", "19:00"))), "days[0].weekday");
    }

    @Test
    void missingRequiredFieldsAreValidationErrors() throws Exception {
        assertValidationField(save("{}"), "days");
        assertValidationField(save(week("{\"weekday\":1,\"start\":\"10:00\",\"end\":\"19:00\",\"breaks\":[]}")),
                "days[0].isWorking");
        assertValidationField(save(week("{\"weekday\":1,\"isWorking\":true,\"start\":\"10:00\",\"end\":\"19:00\"}")),
                "days[0].breaks");
        assertValidationField(save("{\"days\":[null]}"), "days[0]");
        assertValidationField(save(week("{\"weekday\":1,\"isWorking\":true,\"start\":\"10:00\",\"end\":\"19:00\","
                + "\"breaks\":[null]}")), "days[0].breaks[0]");
        assertValidationField(save(week("{\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}")), "days[0].weekday");
    }

    @Test
    void moreThanSevenDaysIsAValidationError() throws Exception {
        String[] days = new String[8];
        for (int i = 0; i < 8; i++) {
            days[i] = dayOff(i % 7 + 1);
        }
        assertValidationField(save(week(days)), "days");
    }

    // ───────────── Core logic ─────────────

    @Test
    void newMasterHasSevenNonWorkingDays() throws Exception {
        JsonNode days = ok(getWeek(token)).path("days");

        assertThat(days).hasSize(7);
        for (int i = 0; i < 7; i++) {
            assertThat(days.get(i).toString()).isEqualTo("{\"weekday\":" + (i + 1)
                    + ",\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}");
        }
    }

    @Test
    void mondayToSaturdayLeavesSundayNonWorkingAndEventIsRecorded() throws Exception {
        ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00")), day(2, "10:00", "19:00"), day(3, "10:00", "19:00"),
                day(4, "10:00", "19:00", pause("15:00", "15:15")), day(5, "10:00", "19:00"), day(6, "10:00", "19:00"))));

        JsonNode days = ok(getWeek(token)).path("days");
        assertThat(days).hasSize(7);
        for (int i = 0; i < 6; i++) {
            assertThat(days.get(i).path("weekday").asInt()).isEqualTo(i + 1);
            assertThat(days.get(i).path("isWorking").asBoolean()).isTrue();
        }
        assertThat(days.get(6).toString()).isEqualTo("{\"weekday\":7,\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}");
        assertThat(days.get(0).path("breaks").get(0).toString()).isEqualTo("{\"start\":\"13:00\",\"end\":\"14:00\"}");
    }

    @Test
    void successfulPutWritesOneWorkingHoursUpdatedEvent() throws Exception {
        ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00")), day(2, "10:00", "19:00"), day(3, "10:00", "19:00"),
                day(4, "10:00", "19:00", pause("15:00", "15:15")), day(5, "10:00", "19:00"), dayOff(6))));

        List<Map<String, Object>> events = jdbc.queryForList("SELECT actor_user_id, entity_id, "
                + "(properties->>'workingDays')::int AS working_days, (properties->>'breaks')::int AS breaks, "
                + "(SELECT count(*) FROM jsonb_object_keys(properties)) AS key_count "
                + "FROM domain_events WHERE business_id = ? AND event_type = 'working_hours.updated'", business);
        assertThat(events).hasSize(1);
        Map<String, Object> event = events.get(0);
        assertThat(event.get("actor_user_id")).isEqualTo(user);
        assertThat(event.get("entity_id")).isNull();
        assertThat(event.get("working_days")).isEqualTo(5);
        assertThat(event.get("breaks")).isEqualTo(2);
        assertThat(event.get("key_count")).isEqualTo(2L);
    }

    @Test
    void failedPutWritesNoEvent() throws Exception {
        save(week(day(1, "10:10", "19:00")));
        save("{}");

        assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? "
                + "AND event_type = 'working_hours.updated'", Integer.class, business)).isZero();
    }

    @Test
    void breaksAreReturnedSortedByStart() throws Exception {
        JsonNode saved = ok(save(week(day(1, "10:00", "19:00", pause("16:00", "16:30"), pause("13:00", "14:00")))));

        assertThat(saved.path("days").get(0).path("breaks").toString())
                .isEqualTo("[{\"start\":\"13:00\",\"end\":\"14:00\"},{\"start\":\"16:00\",\"end\":\"16:30\"}]");
        assertThat(ok(getWeek(token)).path("days").get(0).path("breaks").get(0).path("start").asText()).isEqualTo("13:00");
    }

    @Test
    void touchingBreaksAreAcceptedAndStoredAsTwo() throws Exception {
        JsonNode saved = ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00"), pause("14:00", "14:30")))));

        assertThat(saved.path("days").get(0).path("breaks")).hasSize(2);
        assertThat(storedBreaks(business)).isEqualTo(2);
    }

    @Test
    void daysAreReturnedSortedByWeekdayWhateverTheRequestOrder() throws Exception {
        JsonNode saved = ok(save(week(day(5, "10:00", "19:00"), dayOff(2), day(1, "09:00", "18:00"))));

        assertThat(saved.path("days").get(0).path("start").asText()).isEqualTo("09:00");
        assertThat(saved.path("days").get(4).path("start").asText()).isEqualTo("10:00");
        for (int i = 0; i < 7; i++) {
            assertThat(saved.path("days").get(i).path("weekday").asInt()).isEqualTo(i + 1);
        }
    }

    @Test
    void emptyDaysMakeEveryWeekdayNonWorking() throws Exception {
        ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00")), day(2, "10:00", "19:00"))));

        JsonNode saved = ok(save("{\"days\":[]}"));

        assertThat(saved.path("days")).hasSize(7);
        saved.path("days").forEach(day -> assertThat(day.path("isWorking").asBoolean()).isFalse());
        assertThat(storedDays(business)).isZero();
        assertThat(storedBreaks(business)).isZero();
        // booking readiness (release-1 §6.8) needs >= 1 isWorking weekday: GET /v1/me reports `working_hours` as missing
        // once PROFILE-01 exists; until then this is checked at the data level.
        ok(getWeek(token)).path("days").forEach(day -> assertThat(day.path("isWorking").asBoolean()).isFalse());
    }

    @Test
    void putReplacesThePreviousWeekCompletely() throws Exception {
        ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00")), day(2, "10:00", "19:00"))));

        ok(save(week(day(3, "11:00", "17:00"), dayOff(1))));

        JsonNode days = ok(getWeek(token)).path("days");
        assertThat(days.get(0).path("isWorking").asBoolean()).isFalse();
        assertThat(days.get(1).path("isWorking").asBoolean()).isFalse();
        assertThat(days.get(2).path("start").asText()).isEqualTo("11:00");
        assertThat(storedDays(business)).isEqualTo(1);
        assertThat(storedBreaks(business)).isZero();
    }

    @Test
    void invalidRequestLeavesThePreviousScheduleUnchanged() throws Exception {
        ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00")), day(2, "10:00", "19:00"))));
        String before = ok(getWeek(token)).toString();

        // valid Monday, invalid Tuesday: nothing of the request may be stored
        assertInvalid(save(week(day(1, "08:00", "12:00"), day(2, "10:00", "19:00", pause("13:00", "14:00"),
                pause("13:30", "15:00")))), "break_overlap", 2, 1);
        save(week(day(1, "08:00", "12:00"), day(2, "10:10", "19:00")));
        save("{\"days\":[{\"weekday\":9}]}");

        assertThat(ok(getWeek(token)).toString()).isEqualTo(before);
    }

    @Test
    void weeklyIntervalsReadsTheStoredSchedule() throws Exception {
        ok(save(week(day(1, "10:00", "19:00", pause("16:00", "16:30"), pause("13:00", "14:00")), day(2, "09:00", "12:00"))));

        assertThat(scheduleService.weeklyIntervals(business, 1)).containsExactly(
                new TimeRange(LocalTime.of(10, 0), LocalTime.of(13, 0)),
                new TimeRange(LocalTime.of(14, 0), LocalTime.of(16, 0)),
                new TimeRange(LocalTime.of(16, 30), LocalTime.of(19, 0)));
        assertThat(scheduleService.weeklyIntervals(business, 2))
                .containsExactly(new TimeRange(LocalTime.of(9, 0), LocalTime.of(12, 0)));
        assertThat(scheduleService.weeklyIntervals(business, 3)).isEmpty();
    }

    @Test
    void existingAppointmentsAreNeverChanged() throws Exception {
        ok(save(week(day(1, "10:00", "19:00"))));
        UUID client = UUID.randomUUID();
        UUID appointment = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, ?)", client, business, "Test Client");
        // Monday 2026-12-07 18:00-19:00 Asia/Baku (UTC+4)
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, "
                + "source) VALUES (?, ?, ?, 'Haircut', 60, '2026-12-07T14:00:00Z'::timestamptz, '2026-12-07T15:00:00Z'::timestamptz, "
                + "'manual')", appointment, business, client);
        Map<String, Object> before = jdbc.queryForMap("SELECT * FROM appointments WHERE id = ?", appointment);

        ok(save(week(day(1, "10:00", "17:00"))));

        assertThat(jdbc.queryForMap("SELECT * FROM appointments WHERE id = ?", appointment)).isEqualTo(before);
        assertThat(before).containsEntry("status", "scheduled");
    }

    @Test
    void parallelReplacesAreSerializedAndLeaveOneConsistentWeek() throws Exception {
        String monday = week(day(1, "10:00", "19:00", pause("13:00", "14:00")));
        String tuesday = week(day(2, "09:00", "18:00"));
        ExecutorService pool = Executors.newFixedThreadPool(2);
        CyclicBarrier barrier = new CyclicBarrier(2);
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (String body : List.of(monday, tuesday)) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return save(body);
                }));
            }
            for (Future<MvcResult> future : futures) {
                ok(future.get(30, TimeUnit.SECONDS));
            }
        } finally {
            pool.shutdownNow();
        }

        assertThat(storedDays(business)).isEqualTo(1);
        boolean mondayWon = jdbc.queryForObject("SELECT count(*) FROM working_days WHERE business_id = ? AND weekday = 1",
                Integer.class, business) == 1;
        assertThat(storedBreaks(business)).isEqualTo(mondayWon ? 1 : 0);
    }

    // ───────────── Error handling and security ─────────────

    @Test
    void withoutBearerBothEndpointsAreUnauthorized() throws Exception {
        for (MvcResult result : List.of(
                mvc.perform(get(URL)).andReturn(),
                mvc.perform(put(URL).contentType(MediaType.APPLICATION_JSON).content(week(day(1, "10:00", "19:00")))).andReturn())) {
            assertThat(result.getResponse().getStatus()).isEqualTo(401);
            assertThat(ErrorResponseContract.assertConforms(result.getResponse().getContentAsString()).path("code").asText())
                    .isEqualTo("UNAUTHORIZED");
        }
        assertThat(storedDays(business)).isZero();
    }

    @Test
    void userWithoutBusinessIsUnauthorized() throws Exception {
        String lonelyToken = jwtService.issueAccessToken(createUser());

        assertThat(getWeek(lonelyToken).getResponse().getStatus()).isEqualTo(401);
        assertThat(save(lonelyToken, week(day(1, "10:00", "19:00"))).getResponse().getStatus()).isEqualTo(401);
    }

    @Test
    void eachMasterReadsAndWritesOnlyTheirOwnSchedule() throws Exception {
        UUID otherUser = createUser();
        UUID otherBusiness = createBusiness(otherUser);
        String otherToken = jwtService.issueAccessToken(otherUser);

        ok(save(week(day(1, "10:00", "19:00", pause("13:00", "14:00")))));
        ok(save(otherToken, week(day(1, "08:00", "12:00"), day(2, "08:00", "12:00"))));

        JsonNode mine = ok(getWeek(token)).path("days");
        JsonNode theirs = ok(getWeek(otherToken)).path("days");
        assertThat(mine.get(0).path("start").asText()).isEqualTo("10:00");
        assertThat(mine.get(1).path("isWorking").asBoolean()).isFalse();
        assertThat(theirs.get(0).path("start").asText()).isEqualTo("08:00");
        assertThat(theirs.get(0).path("breaks")).isEmpty();
        assertThat(theirs.get(1).path("isWorking").asBoolean()).isTrue();
        assertThat(storedDays(business)).isEqualTo(1);
        assertThat(storedDays(otherBusiness)).isEqualTo(2);

        // replacing one master's week does not touch the other's
        ok(save(week(dayOff(1))));
        assertThat(storedDays(otherBusiness)).isEqualTo(2);
    }

    // ───────────── API contract ─────────────

    @Test
    void requestExamplesAndResponsesConformToTheSpec() throws Exception {
        String request = week(day(1, "10:00", "19:00", pause("13:00", "14:00")), dayOff(7));
        SpecSchemaContract.assertConforms("WorkingHours", request);

        String body = save(request).getResponse().getContentAsString();
        JsonNode json = SpecSchemaContract.assertConforms("WorkingHours", body);
        assertThat(json.path("days")).hasSize(7);
        SpecSchemaContract.assertConforms("WorkingHours", getWeek(token).getResponse().getContentAsString());
    }
}
