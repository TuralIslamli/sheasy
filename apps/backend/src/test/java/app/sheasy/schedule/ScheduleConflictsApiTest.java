package app.sheasy.schedule;

import static app.sheasy.schedule.WorkingHoursApiTest.day;
import static app.sheasy.schedule.WorkingHoursApiTest.pause;
import static app.sheasy.schedule.WorkingHoursApiTest.week;
import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;

/** PROFILE-05 rules 12–14: {@code GET /v1/me/schedule-conflicts}. */
class ScheduleConflictsApiTest extends ScheduleTestBase {

    /** Mon–Fri 10:00–18:00 with a break 13:00–14:00; Sat, Sun non-working. */
    private static final String WEEK = week(day(1, "10:00", "18:00", pause("13:00", "14:00")),
            day(2, "10:00", "18:00", pause("13:00", "14:00")), day(3, "10:00", "18:00", pause("13:00", "14:00")),
            day(4, "10:00", "18:00", pause("13:00", "14:00")), day(5, "10:00", "18:00", pause("13:00", "14:00")));

    /** 200, {@code Cache-Control: no-store} and a body that conforms to {@code ScheduleConflictsResponse}. */
    private JsonNode ok(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        assertThat(result.getResponse().getHeader(HttpHeaders.CACHE_CONTROL)).isEqualTo("no-store");
        return SpecSchemaContract.assertConforms("ScheduleConflictsResponse", content);
    }

    private static List<String> ids(JsonNode body) {
        List<String> ids = new ArrayList<>();
        body.path("items").forEach(item -> ids.add(item.path("appointmentId").asText()));
        return ids;
    }

    @Test
    void testVectorsC1ToC8() throws Exception {
        clock.startAt(baku("2026-12-01T09:00:00"));
        workingHours(token, WEEK);
        dayOff(create(LocalDate.parse("2026-12-24"), LocalDate.parse("2026-12-26")), 201);
        UUID client = client(business, "Aysel Məmmədova", "+994501112233");
        UUID c1 = appointment(business, client, "scheduled", baku("2026-12-24T11:00:00"), 60);
        UUID c2 = appointment(business, client, "scheduled", baku("2026-12-02T12:30:00"), 60);
        UUID c3 = appointment(business, client, "scheduled", baku("2026-12-02T17:30:00"), 60);
        UUID c4 = appointment(business, client, "scheduled", baku("2026-12-05T11:00:00"), 60);
        appointment(business, client, "scheduled", baku("2026-12-02T14:00:00"), 60); // C5
        appointment(business, client, "cancelled", baku("2026-12-24T11:00:00"), 60); // C6
        appointment(business, client, "scheduled", baku("2026-11-30T11:00:00"), 60); // C7
        UUID c8 = appointment(business, client, "scheduled", baku("2026-12-26T11:00:00"), 60);
        // Extra: today before now (past, outside hours), completed and no_show on a day off, exactly the break edges.
        appointment(business, client, "scheduled", baku("2026-12-01T08:00:00"), 30);
        appointment(business, client, "completed", baku("2026-12-25T11:00:00"), 60);
        appointment(business, client, "no_show", baku("2026-12-05T12:00:00"), 60);
        appointment(business, client, "scheduled", baku("2026-12-03T12:00:00"), 60); // ends at 13:00 = break start
        appointment(business, client, "scheduled", baku("2026-12-03T17:00:00"), 60); // ends at 18:00

        JsonNode body = ok(conflicts(token, "from", "2026-12-01", "to", "2026-12-31"));

        assertThat(body.path("from").asText()).isEqualTo("2026-12-01");
        assertThat(body.path("to").asText()).isEqualTo("2026-12-31");
        assertThat(body.path("total").asInt()).isEqualTo(5);
        assertThat(ids(body)).containsExactly(c2.toString(), c3.toString(), c4.toString(), c1.toString(), c8.toString());
        List<String> reasons = new ArrayList<>();
        body.path("items").forEach(item -> reasons.add(item.path("reason").asText()));
        assertThat(reasons).containsExactly("outside_working_hours", "outside_working_hours", "outside_working_hours",
                "day_off", "day_off");
        JsonNode first = body.path("items").get(0);
        assertThat(first.path("localDate").asText()).isEqualTo("2026-12-02");
        assertThat(first.path("localTime").asText()).isEqualTo("12:30");
        assertThat(first.path("startsAt").asText()).isEqualTo("2026-12-02T08:30:00Z");
        assertThat(first.path("serviceName").asText()).isEqualTo("Manikür");
        assertThat(first.path("source").asText()).isEqualTo("manual");
        assertThat(first.path("client").path("id").asText()).isEqualTo(client.toString());
        assertThat(first.path("client").path("name").asText()).isEqualTo("Aysel Məmmədova");
        assertThat(first.path("client").path("phoneNumber").asText()).isEqualTo("+994501112233");
    }

    @Test
    void conflictsListsAllSourcesAndNeverChangesAppointments() throws Exception {
        UUID client = client(business, "Aysel Məmmədova", null);
        UUID online = appointment(business, client, "scheduled", baku(today().plusDays(3) + "T11:00:00"), 60);
        jdbc.update("UPDATE appointments SET source = 'online' WHERE id = ?", online);

        JsonNode body = ok(conflicts(token));

        assertThat(ids(body)).containsExactly(online.toString());
        assertThat(body.path("items").get(0).path("source").asText()).isEqualTo("online");
        assertThat(body.path("items").get(0).path("client").path("phoneNumber").isNull()).isTrue();
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND status = 'scheduled'", online)).isEqualTo(1);
    }

    @Test
    void defaultsAreTodayAndTodayPlus365() throws Exception {
        JsonNode body = ok(conflicts(token));

        assertThat(body.path("from").asText()).isEqualTo(today().toString());
        assertThat(body.path("to").asText()).isEqualTo(today().plusDays(365).toString());
        assertThat(body.path("total").asInt()).isZero();
        assertThat(body.path("items").isEmpty()).isTrue();
    }

    @Test
    void appointmentsOutsideTheRangeAreNotListed() throws Exception {
        UUID client = client(business, "Aysel Məmmədova", null);
        UUID inside = appointment(business, client, "scheduled", baku(today().plusDays(5) + "T23:30:00"), 60); // crosses midnight
        appointment(business, client, "scheduled", baku(today().plusDays(6) + "T00:00:00"), 60);
        appointment(business, client, "scheduled", baku(today().plusDays(4) + "T23:55:00"), 5);

        JsonNode body = ok(conflicts(token, "from", today().plusDays(5).toString(), "to", today().plusDays(5).toString()));

        assertThat(ids(body)).containsExactly(inside.toString());
    }

    @Test
    void only100ItemsButTheFullTotal() throws Exception {
        UUID client = client(business, "Aysel Məmmədova", null);
        Instant start = baku(today().plusDays(1) + "T00:00:00");
        for (int i = 119; i >= 0; i--) {
            appointment(business, client, "scheduled", start.plus(Duration.ofMinutes(10L * i)), 10);
        }

        JsonNode body = ok(conflicts(token));

        assertThat(body.path("total").asInt()).isEqualTo(120);
        assertThat(body.path("items")).hasSize(100);
        List<Instant> starts = new ArrayList<>();
        body.path("items").forEach(item -> starts.add(Instant.parse(item.path("startsAt").asText())));
        assertThat(starts).isSorted().first().isEqualTo(start);
        assertThat(starts.get(99)).isEqualTo(start.plus(Duration.ofMinutes(990)));
    }

    @Test
    void invalidRangesAreValidationErrors() throws Exception {
        assertInvalid(conflicts(token, "from", today().minusDays(1).toString()), "from", "min");
        assertInvalid(conflicts(token, "from", today().toString(), "to", today().plusDays(366).toString()), "to", "max");
        assertInvalid(conflicts(token, "from", today().plusDays(2).toString(), "to", today().plusDays(1).toString()), "to", "min");
        assertInvalid(conflicts(token, "from", today().plusDays(366).toString()), "from", "max");
        assertInvalid(conflicts(token, "from", today().plusDays(366).toString(), "to", today().plusDays(366).toString()), "from", "max");
        ok(conflicts(token, "from", today().plusDays(365).toString())); // default to = today + 365
        assertInvalid(conflicts(token, "from", "2026-13-01"), "from", "format");
        assertInvalid(conflicts(token, "to", "tomorrow"), "to", "format");
        ok(conflicts(token, "from", today().toString(), "to", today().plusDays(365).toString()));
    }

    private void assertField(MvcResult result, String field) throws Exception {
        List<String> fields = new ArrayList<>();
        error(result, 400, "VALIDATION_ERROR").path("details").path("fields").forEach(f -> fields.add(f.path("field").asText()));
        assertThat(fields).containsExactly(field);
    }

    @Test
    void extremeDatesAreValidationErrorsNot500() throws Exception {
        // Leyla F-2: to.plusDays(1) on LocalDate.MAX threw DateTimeException → 500. Field-level code (max or format)
        // depends on whether the converter accepts the 9-digit year; either way it must be a 400 on that field.
        assertField(conflicts(token, "from", "+999999999-12-30", "to", "+999999999-12-31"), "from");
        assertField(conflicts(token, "from", "+999999999-12-31"), "from");
        assertField(conflicts(token, "to", "+999999999-12-31"), "to");
        assertField(conflicts(token, "from", "-999999999-01-01"), "from");
    }

    @Test
    void onlyTheCallersAppointmentsAreConflicts() throws Exception {
        UUID mine = appointment(business, client(business, "Aysel Məmmədova", null), "scheduled",
                baku(today().plusDays(3) + "T11:00:00"), 60);
        UUID theirs = appointment(otherBusiness, client(otherBusiness, "Leyla Həsənova", null), "scheduled",
                baku(today().plusDays(3) + "T12:00:00"), 60);
        dayOffRow(otherBusiness, today().plusDays(3), today().plusDays(3));

        assertThat(ids(ok(conflicts(token)))).containsExactly(mine.toString());
        JsonNode other = ok(conflicts(otherToken));
        assertThat(ids(other)).containsExactly(theirs.toString());
        assertThat(other.path("items").get(0).path("reason").asText()).isEqualTo("day_off");
    }
}
