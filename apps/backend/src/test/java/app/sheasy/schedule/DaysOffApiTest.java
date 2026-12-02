package app.sheasy.schedule;

import static app.sheasy.schedule.WorkingHoursApiTest.day;
import static app.sheasy.schedule.WorkingHoursApiTest.week;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.fasterxml.jackson.databind.JsonNode;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** PROFILE-05 acceptance criteria for {@code /v1/me/days-off} (rules 1–11). */
class DaysOffApiTest extends ScheduleTestBase {

    @Autowired
    ScheduleService scheduleService;

    // ───────────── Validation ─────────────

    @Test
    void startYesterdayIsStartInPast() throws Exception {
        assertReason(create(today().minusDays(1), today()), "start_in_past");
    }

    @Test
    void endBeforeStartIsRejected() throws Exception {
        assertReason(create(today().plusDays(5), today().plusDays(4)), "end_before_start");
    }

    @Test
    void rangeOf366DaysIsTooLongAnd365IsCreated() throws Exception {
        assertReason(create(today(), today().plusDays(366)), "too_long");
        dayOff(create(today(), today().plusDays(365)), 201);
    }

    @Test
    void endAfterTheHorizonIsRejected() throws Exception {
        assertReason(create(today().plusDays(1), today().plusDays(366)), "beyond_horizon");
    }

    @Test
    void reasonsAreCheckedInOrder() throws Exception {
        // past start and end before start → start_in_past; too long and beyond the horizon → too_long
        assertReason(create(today().minusDays(1), today().minusDays(2)), "start_in_past");
        assertReason(create(today().plusDays(10), today().plusDays(400)), "too_long");
    }

    @Test
    void labelOf61CharsIsRejectedAndBlankLabelIsNull() throws Exception {
        assertInvalid(create(range(today(), today(), "a".repeat(61))), "label", "too_long");
        assertThat(dayOff(create(range(today(), today(), "   ")), 201).path("label").isNull()).isTrue();
        assertThat(dayOff(create(range(today().plusDays(1), today().plusDays(1), "ə".repeat(60))), 201).path("label").asText())
                .hasSize(60);
    }

    @Test
    void labelWhitespaceIsCollapsedThenStripped() throws Exception {
        String label = "  Məzuniyyət  \t 2026 ";
        assertThat(dayOff(create(range(today(), today(), label)), 201).path("label").asText()).isEqualTo("Məzuniyyət 2026");
    }

    @Test
    void invalidDatesAreValidationErrors() throws Exception {
        assertInvalid(create("{\"startDate\":\"2026-13-01\",\"endDate\":\"2026-12-01\"}"), "startDate", "format");
        assertInvalid(create("{\"startDate\":\"2027-02-30\",\"endDate\":\"2027-03-01\"}"), "startDate", "format");
        assertInvalid(create("{\"startDate\":\"" + today() + "\",\"endDate\":\"20.12.2026\"}"), "endDate", "format");
    }

    @Test
    void nullMissingAndWrongTypesAreValidationErrorsNot500() throws Exception {
        String end = "\"endDate\":\"" + today() + "\"";
        assertInvalid(create("{" + end + "}"), "startDate", "required");
        assertInvalid(create("{\"startDate\":null," + end + "}"), "startDate", "required");
        assertInvalid(create("{\"startDate\":20261220," + end + "}"), "startDate", "format");
        assertInvalid(create("{\"startDate\":[2026,12,20]," + end + "}"), "startDate", "format");
        assertInvalid(create("{\"startDate\":{\"y\":2026}," + end + "}"), "startDate", "format");
        assertInvalid(create("{\"startDate\":\"" + today() + "\"," + end + ",\"label\":5}"), "label", "format");
        assertInvalid(create("{\"startDate\":\"" + today() + "\"," + end + ",\"label\":[\"x\"]}"), "label", "format");
        error(create("{\"startDate\":"), 400, "VALIDATION_ERROR");
        error(create("[]"), 400, "VALIDATION_ERROR");
        error(create("null"), 400, "VALIDATION_ERROR");
        UUID id = UUID.fromString(dayOff(create(today().plusDays(3), today().plusDays(3)), 201).path("id").asText());
        assertInvalid(edit(id, "{\"startDate\":null}"), "startDate", "required");
        assertInvalid(edit(id, "{\"endDate\":true}"), "endDate", "format");
        error(edit("not-a-uuid", "{\"label\":null}"), 400, "VALIDATION_ERROR");
        error(edit(id, "null"), 400, "VALIDATION_ERROR");
    }

    @Test
    void emptyPatchIsValidationError() throws Exception {
        UUID id = UUID.fromString(dayOff(create(today().plusDays(3), today().plusDays(3)), 201).path("id").asText());
        error(edit(id, "{}"), 400, "VALIDATION_ERROR");
        error(edit(id, "{\"unknown\":1}"), 400, "VALIDATION_ERROR");
    }

    // ───────────── Core logic ─────────────

    @Test
    void createWritesOneEventWithDaysAndWithoutLabel() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        String id = dayOff(create(range(LocalDate.parse("2026-12-20"), LocalDate.parse("2027-01-05"), "Qzxlabelmarker")), 201)
                .path("id").asText();

        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'day_off.created'", business))
                .isEqualTo(1);
        String properties = jdbc.queryForObject("SELECT properties::text FROM domain_events WHERE business_id = ? "
                + "AND event_type = 'day_off.created' AND entity_id = ?::uuid", String.class, business, id);
        assertThat(JSON.readTree(properties)).isEqualTo(JSON.readTree("{\"days\":17}"));
        assertThat(properties).doesNotContain("Qzxlabelmarker");
    }

    @Test
    void singleDayIsCreatedAndListed() throws Exception {
        JsonNode created = dayOff(create(range(today().plusDays(29), today().plusDays(29), "Məzuniyyət")), 201);

        assertThat(created.path("startDate").asText()).isEqualTo(today().plusDays(29).toString());
        assertThat(created.path("endDate").asText()).isEqualTo(created.path("startDate").asText());
        assertThat(created.path("label").asText()).isEqualTo("Məzuniyyət");
        assertThat(dayOffIds(listDaysOff(token))).containsExactly(created.path("id").asText());
    }

    @Test
    void adjacentRangesAreAllowed() throws Exception {
        dayOff(create(today().plusDays(18), today().plusDays(23)), 201);
        dayOff(create(today().plusDays(24), today().plusDays(29)), 201);
        dayOff(create(today().plusDays(17), today().plusDays(17)), 201);
    }

    @Test
    void listIsCurrentAndFutureSortedByStart() throws Exception {
        String later = dayOff(create(today().plusDays(40), today().plusDays(41)), 201).path("id").asText();
        String sooner = dayOff(create(today().plusDays(5), today().plusDays(5)), 201).path("id").asText();
        UUID ongoing = dayOffRow(business, today().minusDays(2), today());
        dayOffRow(business, today().minusDays(10), today().minusDays(1)); // ended yesterday

        assertThat(dayOffIds(listDaysOff(token))).containsExactly(ongoing.toString(), sooner, later);
    }

    @Test
    void rangeThatEndedYesterdayIsNotFound() throws Exception {
        UUID ended = dayOffRow(business, today().minusDays(5), today().minusDays(1));

        assertThat(dayOffIds(listDaysOff(token))).doesNotContain(ended.toString());
        error(edit(ended, "{\"label\":\"x\"}"), 404, "NOT_FOUND");
        error(remove(token, ended), 404, "NOT_FOUND");
        error(edit(UUID.randomUUID(), "{\"label\":\"x\"}"), 404, "NOT_FOUND");
        error(remove(token, UUID.randomUUID()), 404, "NOT_FOUND");
    }

    @Test
    void ongoingRangeKeepsItsPastStartWhenOnlyTheEndChanges() throws Exception {
        UUID ongoing = dayOffRow(business, today().minusDays(3), today().plusDays(5));

        JsonNode updated = dayOff(edit(ongoing, "{\"endDate\":\"" + today().plusDays(2) + "\"}"), 200);
        assertThat(updated.path("startDate").asText()).isEqualTo(today().minusDays(3).toString());
        assertThat(updated.path("endDate").asText()).isEqualTo(today().plusDays(2).toString());
        // Sending the same past start again is «not changed»; a new past start is not allowed.
        dayOff(edit(ongoing, "{\"startDate\":\"" + today().minusDays(3) + "\",\"label\":\"Xəstəlik\"}"), 200);
        assertReason(edit(ongoing, "{\"startDate\":\"" + today().minusDays(1) + "\"}"), "start_in_past");
        assertReason(edit(ongoing, "{\"endDate\":\"" + today().minusDays(4) + "\"}"), "end_before_start");
        assertReason(edit(ongoing, "{\"endDate\":\"" + today().plusDays(366) + "\"}"), "too_long");
    }

    @Test
    void patchChecksTheResultingRangeAndClearsTheLabel() throws Exception {
        UUID id = UUID.fromString(dayOff(create(range(today().plusDays(10), today().plusDays(12), "Məzuniyyət")), 201)
                .path("id").asText());

        assertReason(edit(id, "{\"endDate\":\"" + today().plusDays(9) + "\"}"), "end_before_start");
        assertReason(edit(id, "{\"startDate\":\"" + today().minusDays(1) + "\"}"), "start_in_past");
        assertReason(edit(id, "{\"endDate\":\"" + today().plusDays(366) + "\"}"), "beyond_horizon");
        JsonNode cleared = dayOff(edit(id, "{\"label\":null}"), 200);
        assertThat(cleared.path("label").isNull()).isTrue();
        assertThat(cleared.path("startDate").asText()).isEqualTo(today().plusDays(10).toString());
        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'day_off.created'", business))
                .isEqualTo(1);
    }

    @Test
    void deletingAnOngoingRangeRestoresTheWeeklyScheduleFromToday() throws Exception {
        workingHours(token, week(day(1, "10:00", "18:00"), day(2, "10:00", "18:00"), day(3, "10:00", "18:00"),
                day(4, "10:00", "18:00"), day(5, "10:00", "18:00"), day(6, "10:00", "18:00"), day(7, "10:00", "18:00")));
        UUID ongoing = dayOffRow(business, today().minusDays(3), today().plusDays(1));
        assertThat(scheduleService.effectiveIntervals(business, today())).isEmpty();

        MvcResult deleted = remove(token, ongoing);

        assertThat(deleted.getResponse().getStatus()).isEqualTo(204);
        assertThat(scheduleService.effectiveIntervals(business, today()))
                .containsExactly(new TimeRange(LocalTime.parse("10:00"), LocalTime.parse("18:00")));
        assertThat(count("SELECT count(*) FROM days_off WHERE id = ?", ongoing)).isZero();
    }

    @Test
    void createdDayOffEmptiesEffectiveIntervalsOfEveryDate() throws Exception {
        workingHours(token, week(day(1, "10:00", "18:00"), day(2, "10:00", "18:00"), day(3, "10:00", "18:00"),
                day(4, "10:00", "18:00"), day(5, "10:00", "18:00"), day(6, "10:00", "18:00"), day(7, "10:00", "18:00")));
        LocalDate first = today().plusDays(7);
        LocalDate last = today().plusDays(9);
        dayOff(create(first, last), 201);

        for (LocalDate date = first; !date.isAfter(last); date = date.plusDays(1)) {
            assertThat(scheduleService.effectiveIntervals(business, date)).isEmpty();
        }
        assertThat(scheduleService.effectiveIntervals(business, first.minusDays(1))).hasSize(1);
        assertThat(scheduleService.effectiveIntervals(business, last.plusDays(1))).hasSize(1);
    }

    @Test
    void dayOffNeverChangesAppointments() throws Exception {
        UUID client = client(business, "Aysel Məmmədova", "+994501112233");
        UUID first = appointment(business, client, "scheduled", baku(today().plusDays(10) + "T11:00:00"), 60);
        UUID second = appointment(business, client, "scheduled", baku(today().plusDays(11) + "T15:00:00"), 60);
        String before = jdbc.queryForObject("SELECT string_agg(status || updated_at::text, ',' ORDER BY id) FROM appointments "
                + "WHERE business_id = ?", String.class, business);

        dayOff(create(today().plusDays(10), today().plusDays(11)), 201);

        assertThat(jdbc.queryForObject("SELECT string_agg(status || updated_at::text, ',' ORDER BY id) FROM appointments "
                + "WHERE business_id = ?", String.class, business)).isEqualTo(before).contains("scheduled");
        assertThat(count("SELECT count(*) FROM appointments WHERE id IN (?, ?) AND status = 'scheduled'", first, second)).isEqualTo(2);
        // Only the day-off event: nothing about the appointments, no push or message (D-32).
        assertThat(count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type <> 'day_off.created'", business))
                .isZero();
    }

    // ───────────── Error handling ─────────────

    @Test
    void overlapByOneDateIsConflictWithTheExistingId() throws Exception {
        String existing = dayOff(create(today().plusDays(10), today().plusDays(15)), 201).path("id").asText();

        JsonNode details = error(create(today().plusDays(15), today().plusDays(20)), 409, "DAY_OFF_OVERLAP").path("details");
        assertThat(details.path("conflictingDayOffId").asText()).isEqualTo(existing);
        error(create(today().plusDays(5), today().plusDays(10)), 409, "DAY_OFF_OVERLAP");
        error(create(today().plusDays(11), today().plusDays(12)), 409, "DAY_OFF_OVERLAP");
        error(create(today().plusDays(1), today().plusDays(30)), 409, "DAY_OFF_OVERLAP");
    }

    @Test
    void patchIntoAnotherRangeConflictsButOverItsOwnDatesSucceeds() throws Exception {
        String first = dayOff(create(today().plusDays(10), today().plusDays(12)), 201).path("id").asText();
        String second = dayOff(create(today().plusDays(20), today().plusDays(22)), 201).path("id").asText();

        JsonNode details = error(edit(second, "{\"startDate\":\"" + today().plusDays(12) + "\"}"), 409, "DAY_OFF_OVERLAP")
                .path("details");
        assertThat(details.path("conflictingDayOffId").asText()).isEqualTo(first);
        dayOff(edit(second, "{\"startDate\":\"" + today().plusDays(21) + "\",\"endDate\":\"" + today().plusDays(25) + "\"}"), 200);
        dayOff(edit(second, "{\"startDate\":\"" + today().plusDays(13) + "\"}"), 200); // adjacent to the first
    }

    @Test
    void the101stCurrentRangeIsOverTheLimit() throws Exception {
        for (int i = 0; i < 99; i++) {
            dayOffRow(business, today().plusDays(2L * i + 1), today().plusDays(2L * i + 1));
        }
        dayOffRow(business, today().minusDays(10), today().minusDays(5)); // ended: not counted

        dayOff(create(today().plusDays(300), today().plusDays(300)), 201);
        error(create(today().plusDays(302), today().plusDays(302)), 422, "DAY_OFF_LIMIT");
        dayOff(create(otherToken, range(today().plusDays(302), today().plusDays(302))), 201); // per master
    }

    @Test
    void everyEndpointRequiresBearer() throws Exception {
        UUID id = UUID.randomUUID();
        for (MockHttpServletRequestBuilder request : new MockHttpServletRequestBuilder[] {get(DAYS_OFF),
                post(DAYS_OFF).contentType(MediaType.APPLICATION_JSON).content(range(today(), today())),
                patch(DAYS_OFF + "/" + id).contentType(MediaType.APPLICATION_JSON).content("{\"label\":null}"),
                delete(DAYS_OFF + "/" + id), get(CONFLICTS)}) {
            error(mvc.perform(request).andReturn(), 401, "UNAUTHORIZED");
        }
        assertThat(count("SELECT count(*) FROM days_off WHERE business_id IN (?, ?)", business, otherBusiness)).isZero();
    }

    // ───────────── Security ─────────────

    @Test
    void anotherMastersDayOffIsInvisible() throws Exception {
        String mine = dayOff(create(range(today().plusDays(10), today().plusDays(12), "Məzuniyyət")), 201).path("id").asText();

        assertThat(dayOffIds(listDaysOff(otherToken))).isEmpty();
        error(edit(otherToken, mine, "{\"label\":\"hacked\"}"), 404, "NOT_FOUND");
        error(remove(otherToken, mine), 404, "NOT_FOUND");
        // Overlap is per master: B may take the same dates.
        dayOff(create(otherToken, range(today().plusDays(10), today().plusDays(12))), 201);

        assertThat(jdbc.queryForObject("SELECT label FROM days_off WHERE id = ?::uuid", String.class, mine)).isEqualTo("Məzuniyyət");
        assertThat(dayOffIds(listDaysOff(token))).containsExactly(mine);
    }
}
