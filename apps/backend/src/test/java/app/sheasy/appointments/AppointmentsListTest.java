package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** APPT-01 rule 9: the list is computed by local dates of Asia/Baku (UTC+4, no daylight saving). Rows are inserted directly, so the dates do not depend on today. */
class AppointmentsListTest extends AppointmentsTestBase {

    @Test
    void aLocalDayStartsAtTwentyHundredUtcTheDayBefore() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID before = row(business, owner, "scheduled", Instant.parse("2026-11-30T19:30:00Z"), 30); // 23:30 on Nov 30 in Baku
        UUID first = row(business, owner, "scheduled", Instant.parse("2026-11-30T20:30:00Z"), 30); // 00:30 on Dec 1
        UUID midnight = row(business, owner, "scheduled", Instant.parse("2026-11-30T20:00:00Z"), 30); // 00:00 on Dec 1: included
        UUID last = row(business, owner, "scheduled", Instant.parse("2026-12-01T19:55:00Z"), 5); // 23:55 on Dec 1
        UUID next = row(business, owner, "scheduled", Instant.parse("2026-12-01T20:00:00Z"), 30); // 00:00 on Dec 2: not included

        assertThat(ids(list("2026-12-01", "2026-12-01"))).containsExactly(midnight.toString(), first.toString(), last.toString());
        assertThat(ids(list("2026-11-30", "2026-11-30"))).containsExactly(before.toString());
        assertThat(ids(list("2026-12-02", "2026-12-02"))).containsExactly(next.toString());
        assertThat(ids(list("2026-11-30", "2026-12-02"))).hasSize(5);
    }

    @Test
    void theListIsSortedByStartAndCarriesTheClient() throws Exception {
        UUID owner = client(business, "Leyla Əliyeva", "+994551112233");
        UUID late = row(business, owner, "completed", Instant.parse("2026-12-03T10:00:00Z"), 30);
        UUID early = row(business, owner, "scheduled", Instant.parse("2026-12-01T10:00:00Z"), 30);
        UUID middle = row(business, owner, "cancelled", Instant.parse("2026-12-02T10:00:00Z"), 30);

        var result = list("2026-12-01", "2026-12-07");

        assertThat(ids(result)).containsExactly(early.toString(), middle.toString(), late.toString());
        assertThat(JSON.readTree(result.getResponse().getContentAsString()).path("items").get(0).path("client").path("name").asText())
                .isEqualTo("Leyla Əliyeva");
    }

    @Test
    void anEmptyRangeIsAnEmptyList() throws Exception {
        assertThat(ids(list("2026-12-01", "2026-12-07"))).isEmpty();
    }

    @Test
    void theStatusFilterTakesCommaSeparatedValues() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID scheduled = row(business, owner, "scheduled", Instant.parse("2026-12-01T10:00:00Z"), 30);
        UUID completed = row(business, owner, "completed", Instant.parse("2026-12-01T11:00:00Z"), 30);
        UUID cancelled = row(business, owner, "cancelled", Instant.parse("2026-12-01T12:00:00Z"), 30);
        UUID noShow = row(business, owner, "no_show", Instant.parse("2026-12-01T13:00:00Z"), 30);

        assertThat(ids(list("2026-12-01", "2026-12-01"))).containsExactly(scheduled.toString(), completed.toString(), cancelled.toString(), noShow.toString());
        assertThat(ids(list("2026-12-01", "2026-12-01", "status", "scheduled,completed"))).containsExactly(scheduled.toString(), completed.toString());
        assertThat(ids(list("2026-12-01", "2026-12-01", "status", "no_show"))).containsExactly(noShow.toString());
        assertThat(ids(list("2026-12-01", "2026-12-01", "status", "cancelled,cancelled"))).containsExactly(cancelled.toString());
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "done", "Scheduled", "scheduled,", ",scheduled", "scheduled,,completed", "scheduled, completed", "scheduled;completed", "%00"})
    void anInvalidStatusFilterIs400(String status) throws Exception {
        assertInvalid(list("2026-12-01", "2026-12-01", "status", status), "status");
    }

    @Test
    void sixtyTwoDaysAreAllowedAndSixtyThreeAreNot() throws Exception {
        UUID owner = client(business, "Leyla", null);
        UUID inside = row(business, owner, "scheduled", Instant.parse("2027-02-01T10:00:00Z"), 30); // Feb 1 is day 62 after Dec 1

        assertThat(ids(list("2026-12-01", "2027-02-01"))).containsExactly(inside.toString());
        assertInvalid(list("2026-12-01", "2027-02-02"), "to");
    }

    @Test
    void toBeforeFromIsInvalidAndEqualDatesAreOneDay() throws Exception {
        assertInvalid(list("2026-12-02", "2026-12-01"), "to");
        assertThat(ids(list("2026-12-02", "2026-12-02"))).isEmpty();
    }

    @ParameterizedTest
    @ValueSource(strings = {"2026-13-01", "2026-02-30", "01.12.2026", "2026-12-1", "12/01/2026", "tomorrow", "", "2026-12-01T00:00:00Z", "1999-12-31", "2101-01-01"})
    void anInvalidDateIs400Not500(String date) throws Exception {
        error(list(date, "2026-12-01"), 400, "VALIDATION_ERROR");
        error(list("2026-12-01", date), 400, "VALIDATION_ERROR");
    }

    @Test
    void fromAndToAreRequired() throws Exception {
        assertInvalid(send(get(URL).param("to", "2026-12-01"), token), "from");
        assertInvalid(send(get(URL).param("from", "2026-12-01"), token), "to");
    }

    @Test
    void theListNeedsAToken() throws Exception {
        var result = mvc.perform(get(URL).param("from", "2026-12-01")
                .param("to", "2026-12-01")).andReturn();

        error(result, 401, "UNAUTHORIZED");
    }
}
