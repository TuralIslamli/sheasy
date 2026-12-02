package app.sheasy.schedule;

import static app.sheasy.schedule.WorkingHoursApiTest.day;
import static app.sheasy.schedule.WorkingHoursApiTest.pause;
import static app.sheasy.schedule.WorkingHoursApiTest.week;
import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;

/**
 * QA boundary cases for PROFILE-05 (Idrak). Every test fixes the clock first, so nothing depends on the real date or on
 * running near midnight in Asia/Baku. 2026-12-01 is a Tuesday.
 */
class DaysOffQaBoundaryTest extends ScheduleTestBase {

    /** Mon–Fri 10:00–18:00 with a break 13:00–14:00; Sat, Sun non-working (the spec's test-vector master). */
    private static final String WEEK = week(day(1, "10:00", "18:00", pause("13:00", "14:00")),
            day(2, "10:00", "18:00", pause("13:00", "14:00")), day(3, "10:00", "18:00", pause("13:00", "14:00")),
            day(4, "10:00", "18:00", pause("13:00", "14:00")), day(5, "10:00", "18:00", pause("13:00", "14:00")));

    private static final String EVERY_DAY = week(day(1, "10:00", "18:00"), day(2, "10:00", "18:00"), day(3, "10:00", "18:00"),
            day(4, "10:00", "18:00"), day(5, "10:00", "18:00"), day(6, "10:00", "18:00"), day(7, "10:00", "18:00"));

    @Autowired
    ScheduleService scheduleService;

    private static LocalDate d(String date) {
        return LocalDate.parse(date);
    }

    private JsonNode ok(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).isEqualTo("no-store");
        return SpecSchemaContract.assertConforms("ScheduleConflictsResponse", content);
    }

    /** {@code "localDate localTime reason"} of every item, in response order. */
    private static List<String> items(JsonNode body) {
        List<String> items = new ArrayList<>();
        body.path("items").forEach(item -> items.add(item.path("localDate").asText() + " " + item.path("localTime").asText()
                + " " + item.path("reason").asText()));
        return items;
    }

    /** Moves the clock and re-issues the caller's token, which would be expired months ahead. */
    private void moveClockTo(String bakuDateTime) {
        clock.startAt(baku(bakuDateTime));
        UUID user = jdbc.queryForObject("SELECT user_id FROM business_members WHERE business_id = ?", UUID.class, business);
        token = jwtService.issueAccessToken(user);
    }

    private String id(MvcResult result, int status) throws Exception {
        return dayOff(result, status).path("id").asText();
    }

    // ───────────── dates ─────────────

    @Test
    void dayOffExactlyTodayEmptiesTodayAndDeletingItRestoresIt() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, WEEK);
        UUID client = client(business, "Aysel Məmmədova", null);
        appointment(business, client, "scheduled", baku("2026-12-01T08:00:00"), 30); // already past
        UUID later = appointment(business, client, "scheduled", baku("2026-12-01T11:00:00"), 60);

        String id = id(create(d("2026-12-01"), d("2026-12-01")), 201);

        assertThat(dayOffIds(listDaysOff(token))).containsExactly(id);
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-01"))).isEmpty();
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-02"))).hasSize(2);
        JsonNode body = ok(conflicts(token, "from", "2026-12-01", "to", "2026-12-01"));
        assertThat(items(body)).containsExactly("2026-12-01 11:00 day_off");
        assertThat(body.path("items").get(0).path("appointmentId").asText()).isEqualTo(later.toString());

        assertThat(remove(token, id).getResponse().getStatus()).isEqualTo(204);
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-01"))).hasSize(2);
        assertThat(ok(conflicts(token)).path("total").asInt()).isZero();
    }

    @Test
    void singleDayOnTheHorizonIsCreatedAndOneDayLaterIsBeyondIt() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));

        dayOff(create(d("2027-12-01"), d("2027-12-01")), 201); // today + 365
        assertReason(create(d("2027-12-02"), d("2027-12-02")), "beyond_horizon");
        dayOff(create(d("2026-12-02"), d("2027-11-30")), 201); // 363 days, right up to the horizon day
        ok(conflicts(token, "from", "2027-12-01", "to", "2027-12-01"));
    }

    @Test
    void rangeAcrossNewYear() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, WEEK);
        UUID client = client(business, "Aysel Məmmədova", null);
        appointment(business, client, "scheduled", baku("2026-12-29T11:00:00"), 60); // Tue, before the range
        appointment(business, client, "scheduled", baku("2026-12-31T11:00:00"), 60); // Thu, inside
        appointment(business, client, "scheduled", baku("2027-01-01T11:00:00"), 60); // Fri, inside
        appointment(business, client, "scheduled", baku("2027-01-03T11:00:00"), 60); // Sun, after: non-working
        appointment(business, client, "scheduled", baku("2027-01-04T11:00:00"), 60); // Mon, after: working

        String id = id(create(range(d("2026-12-30"), d("2027-01-02"), "Yeni il")), 201);

        String properties = jdbc.queryForObject("SELECT properties::text FROM domain_events WHERE entity_id = ?::uuid",
                String.class, id);
        assertThat(JSON.readTree(properties)).isEqualTo(JSON.readTree("{\"days\":4}"));
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-29"))).hasSize(2);
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-30"))).isEmpty();
        assertThat(scheduleService.effectiveIntervals(business, d("2027-01-02"))).isEmpty();
        assertThat(scheduleService.effectiveIntervals(business, d("2027-01-04"))).hasSize(2);
        assertThat(items(ok(conflicts(token, "from", "2026-12-28", "to", "2027-01-04")))).containsExactly(
                "2026-12-31 11:00 day_off", "2027-01-01 11:00 day_off", "2027-01-03 11:00 outside_working_hours");
        error(create(d("2027-01-02"), d("2027-01-03")), 409, "DAY_OFF_OVERLAP");
        dayOff(create(d("2027-01-03"), d("2027-01-03")), 201); // adjacent across the year boundary
    }

    @Test
    void leapDay2028IsTheHorizonOneYearBefore() throws Exception {
        moveClockTo("2027-03-01T09:00:00"); // today + 365 = 2028-02-29
        workingHours(token, EVERY_DAY);
        appointment(business, client(business, "Aysel Məmmədova", null), "scheduled", baku("2028-02-29T11:00:00"), 60);

        assertInvalid(create("{\"startDate\":\"2027-02-29\",\"endDate\":\"2027-03-01\"}"), "startDate", "format");
        assertReason(create(d("2028-03-01"), d("2028-03-01")), "beyond_horizon");
        dayOff(create(d("2028-02-29"), d("2028-02-29")), 201);

        assertThat(scheduleService.effectiveIntervals(business, d("2028-02-28"))).hasSize(1);
        assertThat(scheduleService.effectiveIntervals(business, d("2028-02-29"))).isEmpty();
        assertThat(scheduleService.effectiveIntervals(business, d("2028-03-01"))).hasSize(1);
        assertThat(items(ok(conflicts(token, "from", "2028-02-28", "to", "2028-03-01"))))
                .containsExactly("2028-02-29 11:00 day_off");
    }

    @Test
    void wholeLeapYearIs365DaysApartAnd366DaysOff() throws Exception {
        moveClockTo("2028-01-01T09:00:00"); // today + 365 = 2028-12-31

        assertReason(create(d("2028-01-01"), d("2029-01-01")), "too_long");
        String id = id(create(d("2028-01-01"), d("2028-12-31")), 201);

        String properties = jdbc.queryForObject("SELECT properties::text FROM domain_events WHERE entity_id = ?::uuid",
                String.class, id);
        assertThat(JSON.readTree(properties)).isEqualTo(JSON.readTree("{\"days\":366}"));
    }

    // ───────────── PATCH / DELETE of ongoing and past ranges ─────────────

    @Test
    void patchMovesTheStartOfAnOngoingRangeToTodayOrLater() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, EVERY_DAY);
        UUID ongoing = dayOffRow(business, d("2026-11-28"), d("2026-12-06"));

        assertThat(dayOff(edit(ongoing, "{\"startDate\":\"2026-12-01\"}"), 200).path("startDate").asText()).isEqualTo("2026-12-01");
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-01"))).isEmpty();
        assertThat(dayOff(edit(ongoing, "{\"startDate\":\"2026-12-02\"}"), 200).path("startDate").asText()).isEqualTo("2026-12-02");
        assertThat(scheduleService.effectiveIntervals(business, d("2026-12-01"))).hasSize(1);
        // The old past start is now a change, so it is refused.
        assertReason(edit(ongoing, "{\"startDate\":\"2026-11-28\"}"), "start_in_past");
        assertThat(count("SELECT count(*) FROM days_off WHERE id = ? AND start_date = '2026-12-02' AND end_date = '2026-12-06'",
                ongoing)).isEqualTo(1);
    }

    /** Rufat's assumption (observed): an ongoing range may be ended in the past by PATCH; it then disappears. */
    @Test
    void patchCanEndAnOngoingRangeYesterday() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        UUID ongoing = dayOffRow(business, d("2026-11-28"), d("2026-12-06"));

        dayOff(edit(ongoing, "{\"endDate\":\"2026-11-30\"}"), 200);

        assertThat(dayOffIds(listDaysOff(token))).isEmpty();
        error(edit(ongoing, "{\"label\":\"x\"}"), 404, "NOT_FOUND");
    }

    @Test
    void rangeEndingTodayIsStillCurrentAndOneEndedYesterdayIsNot() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        UUID endsToday = dayOffRow(business, d("2026-11-25"), d("2026-12-01"));
        UUID endedYesterday = dayOffRow(business, d("2026-11-20"), d("2026-11-30"));

        assertThat(dayOffIds(listDaysOff(token))).containsExactly(endsToday.toString());
        error(remove(token, endedYesterday), 404, "NOT_FOUND");
        assertThat(count("SELECT count(*) FROM days_off WHERE id = ?", endedYesterday)).isEqualTo(1);
        assertThat(remove(token, endsToday).getResponse().getStatus()).isEqualTo(204);
    }

    // ───────────── limit ─────────────

    @Test
    void hundredCurrentRangesPlusOnePastBlockTheNextButNotPatchOrDelete() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        dayOffRow(business, d("2026-11-25"), d("2026-12-01")); // ends today: counts
        List<UUID> future = new ArrayList<>();
        for (int i = 0; i < 99; i++) {
            future.add(dayOffRow(business, d("2026-12-02").plusDays(2L * i), d("2026-12-02").plusDays(2L * i)));
        }
        dayOffRow(business, d("2026-11-01"), d("2026-11-10")); // ended: not counted

        error(create(d("2027-09-01"), d("2027-09-01")), 422, "DAY_OFF_LIMIT");
        dayOff(edit(future.get(0), "{\"label\":\"Məzuniyyət\"}"), 200); // PATCH never counts as a new range
        assertThat(remove(token, future.get(1)).getResponse().getStatus()).isEqualTo(204);
        dayOff(create(d("2027-09-01"), d("2027-09-01")), 201);
        error(create(d("2027-09-03"), d("2027-09-03")), 422, "DAY_OFF_LIMIT");
    }

    @Test
    void validationAndOverlapComeBeforeTheLimit() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        for (int i = 0; i < 100; i++) {
            dayOffRow(business, d("2026-12-02").plusDays(2L * i), d("2026-12-02").plusDays(2L * i));
        }

        assertReason(create(d("2026-11-30"), d("2026-11-30")), "start_in_past");
        error(create(d("2026-12-02"), d("2026-12-02")), 409, "DAY_OFF_OVERLAP");
        error(create(d("2026-12-03"), d("2026-12-03")), 422, "DAY_OFF_LIMIT");
    }

    // ───────────── label ─────────────

    @Test
    void labelLengthIsCountedInCodePointsIncludingEmoji() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        String sixtyEmoji = "🏖".repeat(60); // 60 code points, 120 UTF-16 units
        String id = id(create(range(d("2026-12-10"), d("2026-12-10"), sixtyEmoji)), 201);
        assertThat(jdbc.queryForObject("SELECT label FROM days_off WHERE id = ?::uuid", String.class, id)).isEqualTo(sixtyEmoji);
        assertInvalid(create(range(d("2026-12-11"), d("2026-12-11"), "🏖".repeat(61))), "label", "too_long");

        String mixed = "Məzuniyyət 🏖 " + "ə".repeat(47); // 10 + 1 + 1 + 1 + 47 = 60
        assertThat(dayOff(create(range(d("2026-12-12"), d("2026-12-12"), mixed)), 201).path("label").asText()).isEqualTo(mixed);

        // A ZWJ family emoji is one visible symbol but 5 code points: 12 fit, 13 do not.
        String family = "👨‍👩‍👧";
        dayOff(create(range(d("2026-12-13"), d("2026-12-13"), family.repeat(12))), 201);
        assertInvalid(create(range(d("2026-12-14"), d("2026-12-14"), family.repeat(13))), "label", "too_long");
    }

    // ───────────── conflicts ─────────────

    @Test
    void conflictEdgesAroundTheBreakAndTheEndOfTheDay() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, WEEK);
        UUID client = client(business, "Aysel Məmmədova", null);
        appointment(business, client, "scheduled", baku("2026-12-02T13:00:00"), 60); // Wed: exactly the break
        appointment(business, client, "scheduled", baku("2026-12-03T17:55:00"), 60); // Thu: 5 min before the end, runs over
        appointment(business, client, "scheduled", baku("2026-12-04T17:55:00"), 5);  // Fri: ends exactly at 18:00
        appointment(business, client, "scheduled", baku("2026-12-06T11:00:00"), 60); // Sun: non-working weekday
        appointment(business, client, "scheduled", baku("2026-12-07T10:00:00"), 180); // Mon: 10:00–13:00, start to break
        appointment(business, client, "scheduled", baku("2026-12-08T12:00:00"), 120); // Tue: across the break
        appointment(business, client, "scheduled", baku("2026-12-09T09:55:00"), 10);  // Wed: 5 min before the start
        appointment(business, client, "scheduled", baku("2026-12-10T14:00:00"), 240); // Thu: 14:00–18:00, break to end
        appointment(business, client, "scheduled", baku("2026-12-11T23:30:00"), 60);  // Fri: crosses midnight

        JsonNode body = ok(conflicts(token, "from", "2026-12-01", "to", "2026-12-31"));

        assertThat(body.path("total").asInt()).isEqualTo(6);
        assertThat(items(body)).containsExactly("2026-12-02 13:00 outside_working_hours", "2026-12-03 17:55 outside_working_hours",
                "2026-12-06 11:00 outside_working_hours", "2026-12-08 12:00 outside_working_hours",
                "2026-12-09 09:55 outside_working_hours", "2026-12-11 23:30 outside_working_hours");
    }

    @Test
    void onlyFutureScheduledAppointmentsAreConflicts() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, WEEK);
        UUID client = client(business, "Aysel Məmmədova", null);
        UUID scheduled = appointment(business, client, "scheduled", baku("2026-12-05T11:00:00"), 60); // Sat
        appointment(business, client, "cancelled", baku("2026-12-05T11:00:00"), 60);
        appointment(business, client, "completed", baku("2026-12-05T11:00:00"), 60);
        appointment(business, client, "no_show", baku("2026-12-05T11:00:00"), 60);
        appointment(business, client, "scheduled", baku("2026-12-01T08:55:00"), 60); // started 5 min ago, before hours

        JsonNode body = ok(conflicts(token));

        assertThat(body.path("total").asInt()).isEqualTo(1);
        assertThat(body.path("items").get(0).path("appointmentId").asText()).isEqualTo(scheduled.toString());
    }

    @Test
    void fromEqualsToIsOneLocalDay() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, WEEK);
        UUID client = client(business, "Aysel Məmmədova", null);
        appointment(business, client, "scheduled", baku("2026-12-01T08:00:00"), 30); // past
        appointment(business, client, "scheduled", baku("2026-12-01T20:00:00"), 60); // today, after hours
        appointment(business, client, "scheduled", baku("2026-12-02T00:00:00"), 60); // tomorrow

        JsonNode body = ok(conflicts(token, "from", "2026-12-01", "to", "2026-12-01"));

        assertThat(body.path("from").asText()).isEqualTo("2026-12-01");
        assertThat(body.path("to").asText()).isEqualTo("2026-12-01");
        assertThat(items(body)).containsExactly("2026-12-01 20:00 outside_working_hours");
        assertInvalid(conflicts(token, "to", "2026-11-30"), "to", "min"); // default from = today
    }

    @Test
    void withoutAnyWorkingDayEveryFutureScheduledAppointmentIsAConflict() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        UUID client = client(business, "Aysel Məmmədova", null);
        appointment(business, client, "scheduled", baku("2026-12-01T08:00:00"), 30); // past
        appointment(business, client, "scheduled", baku("2026-12-02T11:00:00"), 60);
        appointment(business, client, "scheduled", baku("2026-12-10T11:00:00"), 60);
        appointment(business, client, "scheduled", baku("2027-11-30T11:00:00"), 60);
        dayOffRow(business, d("2026-12-10"), d("2026-12-10"));

        // Never saved a week.
        assertThat(items(ok(conflicts(token)))).containsExactly("2026-12-02 11:00 outside_working_hours",
                "2026-12-10 11:00 day_off", "2027-11-30 11:00 outside_working_hours");

        // A saved week with all 7 days non-working gives the same result.
        workingHours(token, week(WorkingHoursApiTest.dayOff(1), WorkingHoursApiTest.dayOff(2), WorkingHoursApiTest.dayOff(3),
                WorkingHoursApiTest.dayOff(4), WorkingHoursApiTest.dayOff(5), WorkingHoursApiTest.dayOff(6),
                WorkingHoursApiTest.dayOff(7)));
        assertThat(ok(conflicts(token)).path("total").asInt()).isEqualTo(3);
    }

    /** Leyla F-1: the stream crosses several 500-row fetches; total stays exact and only the first 100 are returned. */
    @Test
    void twoThousandConflictsAreCountedAcrossFetchBatches() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        UUID client = client(business, "Aysel Məmmədova", null);
        Instant start = baku("2026-12-05T00:00:00");
        dayOffRow(business, d("2026-12-05"), d("2026-12-20"));
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, "
                + "starts_at, ends_at, status, source) SELECT gen_random_uuid(), ?, ?, 'Manikür', 10, 20, "
                + "?::timestamptz + make_interval(mins => 10 * g), ?::timestamptz + make_interval(mins => 10 * g + 10), "
                + "'scheduled', 'manual' FROM generate_series(0, 1999) g", business, client, Timestamp.from(start),
                Timestamp.from(start));

        JsonNode body = ok(conflicts(token));

        assertThat(body.path("total").asInt()).isEqualTo(2000);
        assertThat(body.path("items")).hasSize(100);
        assertThat(Instant.parse(body.path("items").get(0).path("startsAt").asText())).isEqualTo(start);
        assertThat(Instant.parse(body.path("items").get(99).path("startsAt").asText()))
                .isEqualTo(start.plus(Duration.ofMinutes(990)));
        body.path("items").forEach(item -> assertThat(item.path("reason").asText()).isEqualTo("day_off"));
    }
}
