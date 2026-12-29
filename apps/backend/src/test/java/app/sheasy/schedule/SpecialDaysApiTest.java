package app.sheasy.schedule;

import static app.sheasy.schedule.WorkingHoursApiTest.day;
import static app.sheasy.schedule.WorkingHoursApiTest.pause;
import static app.sheasy.schedule.WorkingHoursApiTest.week;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.LocalDate;
import java.util.List;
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
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** FB-10 over HTTP: {@code /v1/me/special-days}, days off and conflicts. Now = Tuesday 2026-12-22 10:00 Baku. */
class SpecialDaysApiTest extends ScheduleTestBase {

    private static final String SPECIAL = "/v1/me/special-days";
    private static final String THURSDAY = "2026-12-24";
    private static final String HOURS = hours("10:00", "17:00", pause("13:00", "15:00"));

    @BeforeEach
    void fixedClock() {
        clock.startAt(baku("2026-12-22T10:00:00"));
        token = tokenAtTheFixedClock(business);
        otherToken = tokenAtTheFixedClock(otherBusiness);
    }

    private String tokenAtTheFixedClock(UUID owned) {
        UUID user = jdbc.queryForObject("SELECT user_id FROM business_members WHERE business_id = ?", UUID.class, owned);
        jdbc.update("UPDATE users SET tokens_valid_after = timestamptz '2026-01-01 00:00:00+00' WHERE id = ?", user);
        return jwtService.issueAccessToken(user);
    }

    private static String hours(String start, String end, String... breaks) {
        return "{\"start\":\"" + start + "\",\"end\":\"" + end + "\",\"breaks\":[" + String.join(",", breaks) + "]}";
    }

    private MvcResult save(String bearer, Object date, String body) throws Exception {
        return send(put(SPECIAL + "/" + date).contentType(MediaType.APPLICATION_JSON).content(body), bearer);
    }

    private MvcResult save(Object date, String body) throws Exception {
        return save(token, date, body);
    }

    private JsonNode saved(Object date, String body) throws Exception {
        MvcResult result = save(date, body);
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms("SpecialDay", content);
    }

    private MvcResult reset(String bearer, Object date) throws Exception {
        return send(delete(SPECIAL + "/" + date), bearer);
    }

    private JsonNode items(String bearer) throws Exception {
        MvcResult result = send(get(SPECIAL), bearer);
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        JsonNode json = JSON.readTree(result.getResponse().getContentAsString());
        assertThat(json.fieldNames()).toIterable().containsExactly("items");
        for (JsonNode item : json.path("items")) {
            SpecSchemaContract.assertConforms("SpecialDay", item.toString());
        }
        return json.path("items");
    }

    private List<String> dates(String bearer) throws Exception {
        return items(bearer).findValuesAsText("date");
    }

    private void specialRow(UUID owner, String date) {
        jdbc.update("INSERT INTO special_days (business_id, local_date, start_time, end_time) VALUES (?, ?::date, '10:00', '17:00')",
                owner, date);
    }

    private void nothingSaved() {
        assertThat(count("SELECT count(*) FROM special_days WHERE business_id = ?", business)).isZero();
        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ?", business)).isZero();
    }

    private List<String> reasons(String date) throws Exception {
        MvcResult result = conflicts(token, "from", date, "to", date);
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return SpecSchemaContract.assertConforms("ScheduleConflictsResponse", content).path("items").findValuesAsText("reason");
    }

    // ───────────── Validation ─────────────

    @Test
    void datesFromTodayToToday365AreAccepted() throws Exception {
        saved("2026-12-22", HOURS);
        saved("2027-12-22", HOURS);
        assertThat(dates(token)).containsExactly("2026-12-22", "2027-12-22");
    }

    @ParameterizedTest
    @CsvSource({"2026-12-21,min", "2027-12-23,max", "24-12-2026,format", "2026-02-30,format", "2026-12-2,format",
            "+12345-01-01,format", "2026-12-24Z,format", "today,format"})
    void badDateIsReportedBeforeTheBody(String date, String code) throws Exception {
        // The body is wrong too: rule 7 reports the date only.
        JsonNode fields = error(save(date, "{}"), 400, "VALIDATION_ERROR").path("details").path("fields");
        assertThat(fields.toString()).isEqualTo("[{\"field\":\"date\",\"code\":\"" + code + "\"}]");
        assertInvalid(save(date, HOURS), "date", code);
        nothingSaved();
    }

    @Test
    void todayIsTheBakuDate() throws Exception {
        clock.startAt(baku("2026-12-24T23:59:00"));
        token = tokenAtTheFixedClock(business);
        saved("2026-12-24", HOURS);

        clock.startAt(baku("2026-12-25T00:01:00")); // 24.12 20:01 UTC

        assertInvalid(save("2026-12-24", HOURS), "date", "min");
        assertThat(dates(token)).isEmpty();
        error(reset(token, "2026-12-24"), 404, "NOT_FOUND");
        saved("2026-12-25", HOURS);
        assertThat(dates(token)).containsExactly("2026-12-25");
    }

    @Test
    void bodyShapeReportsEveryInvalidField() throws Exception {
        assertInvalid(save(THURSDAY, "{\"start\":\"10:00\",\"end\":\"17:00\"}"), "breaks", "required");
        assertInvalid(save(THURSDAY, "{\"start\":\"10:00\",\"end\":\"17:00\",\"breaks\":null}"), "breaks", "required");
        assertInvalid(save(THURSDAY, "{\"start\":\"10:00\",\"end\":\"17:00\",\"breaks\":[null]}"), "breaks[0]", "required");
        assertInvalid(save(THURSDAY, hours("10:00", "24:00")), "end", "pattern");
        assertInvalid(save(THURSDAY, hours("9:00", "17:00")), "start", "pattern");
        assertInvalid(save(THURSDAY, "{\"start\":\"10:00\",\"end\":\"17:00\",\"breaks\":\"x\"}"), "breaks", "format");
        MvcResult many = save(THURSDAY, "{\"start\":null,\"end\":\"x\",\"breaks\":[{\"start\":\"13:00\"},{\"start\":\"1\",\"end\":\"14:00\"}]}");
        assertInvalid(many, "start", "required");
        assertInvalid(many, "end", "pattern");
        assertInvalid(many, "breaks[0].end", "required");
        assertInvalid(many, "breaks[1].start", "pattern");
        for (String body : List.of("null", "[]", "{\"start\":", "")) {
            error(save(THURSDAY, body), 400, "VALIDATION_ERROR");
        }
        nothingSaved();
    }

    @Test
    void hourRulesAreThoseOfTheWeekday() throws Exception {
        assertHours(hours("10:10", "17:00"), "not_on_grid", null);
        assertHours(hours("10:00", "23:50"), "not_on_grid", null);
        assertHours(hours("17:00", "10:00"), "start_not_before_end", null);
        assertHours(hours("10:00", "10:00"), "start_not_before_end", null);
        assertHours(hours("10:00", "17:00", pause("11:00", "11:15"), pause("12:00", "12:15"), pause("13:00", "13:15"),
                pause("14:00", "14:15")), "too_many_breaks", null);
        assertHours(hours("10:00", "14:00", pause("12:30", "15:00")), "break_outside_hours", 0);
        assertHours(hours("10:00", "14:00", pause("10:00", "11:00")), "break_outside_hours", 0);
        assertHours(hours("10:00", "17:00", pause("12:05", "13:00")), "not_on_grid", 0);
        assertHours(hours("10:00", "17:00", pause("13:00", "12:00")), "break_start_not_before_end", 0);
        assertHours(hours("10:00", "17:00", pause("12:30", "13:30"), pause("12:00", "13:00")), "break_overlap", 1);
        nothingSaved();
        saved(THURSDAY, hours("00:00", "23:45", pause("12:00", "13:00"), pause("13:00", "14:00"), pause("15:00", "15:15")));
    }

    private void assertHours(String body, String reason, Integer breakIndex) throws Exception {
        JsonNode details = error(save(THURSDAY, body), 400, "WORKING_HOURS_INVALID").path("details");
        assertThat(details.path("reason").asText()).isEqualTo(reason);
        assertThat(details.path("weekday").asInt()).isEqualTo(4);
        assertThat(details.has("breakIndex")).isEqualTo(breakIndex != null);
        if (breakIndex != null) {
            assertThat(details.path("breakIndex").asInt()).isEqualTo(breakIndex);
        }
    }

    // ───────────── Create, replace, list, delete ─────────────

    @Test
    void putReplacesTheWholeDayAndSortsBreaks() throws Exception {
        saved(THURSDAY, hours("10:00", "19:00", pause("16:00", "16:30"), pause("13:00", "14:00")));
        assertThat(items(token).get(0).path("breaks").findValuesAsText("start")).containsExactly("13:00", "16:00");

        JsonNode replaced = saved(THURSDAY, HOURS);

        assertThat(replaced.path("date").asText()).isEqualTo(THURSDAY);
        assertThat(replaced.path("start").asText()).isEqualTo("10:00");
        assertThat(replaced.path("end").asText()).isEqualTo("17:00");
        assertThat(replaced.path("breaks").toString()).isEqualTo("[{\"start\":\"13:00\",\"end\":\"15:00\"}]");
        assertThat(items(token)).hasSize(1);
        assertThat(items(token).get(0)).isEqualTo(replaced);
        assertThat(count("SELECT count(*) FROM special_day_breaks WHERE business_id = ?", business)).isEqualTo(1);
    }

    @Test
    void listIsSortedAndHasNoPastDays() throws Exception {
        saved("2026-12-31", hours("10:00", "17:00"));
        saved(THURSDAY, HOURS);
        specialRow(business, "2026-12-21");

        assertThat(dates(token)).containsExactly(THURSDAY, "2026-12-31");
        error(reset(token, "2026-12-21"), 404, "NOT_FOUND");
        assertThat(count("SELECT count(*) FROM special_days WHERE business_id = ?", business)).isEqualTo(3);
    }

    @Test
    void deleteRemovesOnceAndUnknownOrBadDatesAreErrors() throws Exception {
        saved(THURSDAY, HOURS);

        assertThat(reset(token, THURSDAY).getResponse().getStatus()).isEqualTo(204);

        error(reset(token, THURSDAY), 404, "NOT_FOUND");
        error(reset(token, "2028-01-01"), 404, "NOT_FOUND");
        assertInvalid(reset(token, "2026-02-30"), "date", "format");
        assertInvalid(reset(token, "+999999-01-01"), "date", "format");
        assertThat(dates(token)).isEmpty();
        assertThat(count("SELECT count(*) FROM special_day_breaks WHERE business_id = ?", business)).isZero();
    }

    @Test
    void onlyPutWritesOneEventWithTheNumberOfBreaks() throws Exception {
        saved(THURSDAY, HOURS);
        reset(token, THURSDAY);

        assertThat(jdbc.queryForList("SELECT event_type || properties::text FROM domain_events WHERE business_id = ?", String.class,
                business)).containsExactly("special_day.saved{\"breaks\": 1}");
    }

    // ───────────── Days off ─────────────

    @Test
    void putOpensASingleDateDayOff() throws Exception {
        LocalDate date = LocalDate.parse("2026-12-31");
        dayOff(create(range(date, date, "Bayram")), 201);
        String neighbour = dayOff(create(date.plusDays(1), date.plusDays(1)), 201).path("id").asText();

        saved(date, HOURS);

        assertThat(dayOffIds(listDaysOff(token))).containsExactly(neighbour);
        assertThat(dates(token)).containsExactly("2026-12-31");
    }

    @ParameterizedTest
    @ValueSource(strings = {"2026-12-22", THURSDAY, "2027-01-05"})
    void putInsideALongerDayOffConflictsAndChangesNothing(String date) throws Exception {
        // An ongoing range: it started before today.
        UUID vacation = dayOffRow(business, LocalDate.parse("2026-12-20"), LocalDate.parse("2027-01-05"));

        JsonNode details = error(save(date, HOURS), 409, "DAY_OFF_OVERLAP").path("details");

        assertThat(details.path("conflictingDayOffId").asText()).isEqualTo(vacation.toString());
        assertThat(dayOffIds(listDaysOff(token))).containsExactly(vacation.toString());
        nothingSaved();
    }

    @Test
    void createdDayOffDeletesSpecialDaysOfItsRangeOnly() throws Exception {
        for (String date : List.of("2026-12-23", THURSDAY, "2026-12-25", "2026-12-26")) {
            saved(date, HOURS);
        }
        specialRow(otherBusiness, THURSDAY);

        String id = dayOff(create(LocalDate.parse(THURSDAY), LocalDate.parse("2026-12-25")), 201).path("id").asText();
        assertThat(dates(token)).containsExactly("2026-12-23", "2026-12-26");

        // Extending it removes the special day it now covers; deleting it does not bring anything back.
        dayOff(edit(id, "{\"endDate\":\"2026-12-26\"}"), 200);
        assertThat(dates(token)).containsExactly("2026-12-23");
        remove(token, id);
        assertThat(dates(token)).containsExactly("2026-12-23");
        assertThat(dates(otherToken)).containsExactly(THURSDAY);
    }

    @Test
    void rejectedDayOffKeepsSpecialDays() throws Exception {
        dayOff(create(LocalDate.parse("2026-12-26"), LocalDate.parse("2026-12-27")), 201);
        String single = dayOff(create(LocalDate.parse("2026-12-23"), LocalDate.parse("2026-12-23")), 201).path("id").asText();
        saved(THURSDAY, HOURS);

        error(create(LocalDate.parse(THURSDAY), LocalDate.parse("2026-12-26")), 409, "DAY_OFF_OVERLAP");
        error(edit(single, "{\"endDate\":\"2026-12-26\"}"), 409, "DAY_OFF_OVERLAP");

        assertThat(dates(token)).containsExactly(THURSDAY);
    }

    /** Rule 12: whoever is second wins, a date never keeps both. */
    @Test
    void parallelDayOffAndSpecialDayNeverBothStay() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            for (int run = 0; run < 10; run++) {
                LocalDate date = LocalDate.parse(THURSDAY).plusDays(run);
                CyclicBarrier barrier = new CyclicBarrier(2);
                Future<Integer> off = pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return create(date, date).getResponse().getStatus();
                });
                Future<Integer> special = pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return save(date, HOURS).getResponse().getStatus();
                });
                assertThat(off.get(60, TimeUnit.SECONDS)).isEqualTo(201);
                assertThat(special.get(60, TimeUnit.SECONDS)).isEqualTo(200);
                assertThat(count("SELECT (SELECT count(*) FROM days_off WHERE business_id = ? AND start_date = ?) "
                        + "+ (SELECT count(*) FROM special_days WHERE business_id = ? AND local_date = ?)", business, date, business, date))
                        .as("run %d", run).isEqualTo(1);
            }
        } finally {
            pool.shutdownNow();
        }
    }

    // ───────────── Conflicts ─────────────

    @Test
    void conflictsFollowTheHoursOfTheDateAndAppointmentsStayUntouched() throws Exception {
        workingHours(token, week(day(4, "10:00", "19:00", pause("13:00", "14:00"))));
        UUID client = client(business, "Aysel Məmmədova", "+994501112233");
        appointment(business, client, "scheduled", baku("2026-12-24T17:30:00"), 60); // after the new end
        appointment(business, client, "scheduled", baku("2026-12-24T14:00:00"), 60); // in the longer break
        appointment(business, client, "scheduled", baku("2026-12-24T16:00:00"), 60); // ends exactly at the new end
        appointment(business, client, "scheduled", baku("2026-12-31T17:30:00"), 60); // next Thursday: weekly hours
        appointment(business, client, "cancelled", baku("2026-12-24T18:00:00"), 60);
        appointment(business, client, "completed", baku("2026-12-24T18:00:00"), 60);
        String before = appointments();
        assertThat(reasons(THURSDAY)).isEmpty();

        saved(THURSDAY, HOURS);
        assertThat(reasons(THURSDAY)).containsExactly("outside_working_hours", "outside_working_hours");
        assertThat(reasons("2026-12-31")).isEmpty();
        saved(THURSDAY, hours("10:00", "20:00"));
        assertThat(reasons(THURSDAY)).isEmpty();
        dayOff(create(LocalDate.parse(THURSDAY), LocalDate.parse(THURSDAY)), 201);
        assertThat(reasons(THURSDAY)).containsExactly("day_off", "day_off", "day_off");

        assertThat(appointments()).isEqualTo(before);
    }

    @Test
    void deletingASpecialDayOnANonWorkingWeekdayMakesItsAppointmentAConflict() throws Exception {
        workingHours(token, week(day(4, "10:00", "19:00")));
        appointment(business, client(business, "Aysel Məmmədova", "+994501112233"), "scheduled", baku("2026-12-27T12:00:00"), 60);
        saved("2026-12-27", hours("11:00", "15:00"));
        assertThat(reasons("2026-12-27")).isEmpty();

        assertThat(reset(token, "2026-12-27").getResponse().getStatus()).isEqualTo(204);

        assertThat(reasons("2026-12-27")).containsExactly("outside_working_hours");
    }

    private String appointments() {
        return jdbc.queryForObject("SELECT string_agg(status || starts_at || ends_at || updated_at, ',' ORDER BY id) "
                + "FROM appointments WHERE business_id = ?", String.class, business);
    }

    // ───────────── Security ─────────────

    @Test
    void anotherMastersSpecialDayIsInvisibleAndUntouched() throws Exception {
        saved(THURSDAY, HOURS);

        assertThat(dates(otherToken)).isEmpty();
        error(reset(otherToken, THURSDAY), 404, "NOT_FOUND");
        assertThat(save(otherToken, THURSDAY, hours("12:00", "14:00")).getResponse().getStatus()).isEqualTo(200);
        assertThat(reset(otherToken, THURSDAY).getResponse().getStatus()).isEqualTo(204);

        assertThat(items(token)).hasSize(1);
        assertThat(items(token).get(0).path("start").asText()).isEqualTo("10:00");
        assertThat(items(token).get(0).path("breaks")).hasSize(1);
    }

    @Test
    void everyEndpointRequiresBearer() throws Exception {
        List<MockHttpServletRequestBuilder> requests = List.of(get(SPECIAL), delete(SPECIAL + "/" + THURSDAY),
                put(SPECIAL + "/" + THURSDAY).contentType(MediaType.APPLICATION_JSON).content(HOURS));
        for (MockHttpServletRequestBuilder request : requests) {
            error(mvc.perform(request).andReturn(), 401, "UNAUTHORIZED");
        }
        nothingSaved();
    }
}
