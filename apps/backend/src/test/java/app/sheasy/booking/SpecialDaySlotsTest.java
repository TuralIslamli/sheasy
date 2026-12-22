package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.support.SpecSchemaContract;
import java.sql.Timestamp;
import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;
import java.util.stream.Stream;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * FB-10: public slots and online booking on dates with special hours. Now = Tuesday 2026-12-22 10:00 Baku; the week is
 * 10:00–18:00 on every weekday, the service takes 60 minutes.
 */
class SpecialDaySlotsTest extends BookingTestBase {

    private static final String THURSDAY = "2026-12-24";

    @BeforeEach
    void today() {
        clock.startAt(baku("2026-12-22T10:00"));
    }

    private void special(Master m, String date, String start, String end, String breaks) throws Exception {
        as(m, put("/v1/me/special-days/" + date).contentType(MediaType.APPLICATION_JSON)
                .content("{\"start\":\"" + start + "\",\"end\":\"" + end + "\",\"breaks\":[" + breaks + "]}"), 200);
    }

    private void as(Master m, MockHttpServletRequestBuilder request, int status) throws Exception {
        var response = mvc.perform(request.header("Authorization", "Bearer " + token(m))).andReturn().getResponse();
        assertThat(response.getStatus()).as(response.getContentAsString()).isEqualTo(status);
    }

    private static String pause(String start, String end) {
        return "{\"start\":\"" + start + "\",\"end\":\"" + end + "\"}";
    }

    private String slotsBody(Master m, String date) throws Exception {
        var response = mvc.perform(get("/v1/public/masters/" + m.slug() + "/slots").param("serviceId", m.service().toString())
                .param("from", date).param("to", date).with(r -> {
                    r.setRemoteAddr(randomIp());
                    return r;
                })).andReturn().getResponse();
        assertThat(response.getStatus()).as(response.getContentAsString()).isEqualTo(200);
        return response.getContentAsString();
    }

    private List<String> slots(Master m, String date) throws Exception {
        return SpecSchemaContract.assertConforms("PublicSlotsResponse", slotsBody(m, date)).path("days").get(0).path("slots")
                .findValuesAsText("localTime");
    }

    /** {@code 10:00, 10:15, … last}. */
    private static List<String> every15(int fromMinutes, int toMinutes) {
        return IntStream.rangeClosed(fromMinutes / 15, toMinutes / 15).map(i -> i * 15)
                .mapToObj(m -> "%02d:%02d".formatted(m / 60, m % 60)).toList();
    }

    @Test
    void shorterDayWithABreakAndBackToTheWeek() throws Exception {
        Master m = master();
        List<String> weekly = every15(600, 1020);
        assertThat(slots(m, THURSDAY)).isEqualTo(weekly);

        special(m, THURSDAY, "10:00", "17:00", pause("13:00", "15:00"));

        assertThat(slots(m, THURSDAY)).hasSize(14).startsWith(every15(600, 720).toArray(String[]::new))
                .endsWith(every15(900, 960).toArray(String[]::new));
        assertThat(slots(m, "2026-12-23")).isEqualTo(weekly);
        assertThat(slots(m, "2026-12-31")).as("the next Thursday").isEqualTo(weekly);

        as(m, delete("/v1/me/special-days/" + THURSDAY), 204);
        assertThat(slots(m, THURSDAY)).isEqualTo(weekly);
    }

    @Test
    void shorterDayWithoutBreaksReplacesTheWeeklyBreaks() throws Exception {
        Master m = master();
        jdbc.update("INSERT INTO working_breaks (id, business_id, weekday, start_time, end_time) VALUES (?, ?, 4, '12:00', '13:00')",
                UUID.randomUUID(), m.business());

        special(m, THURSDAY, "11:00", "14:00", "");

        assertThat(slots(m, THURSDAY)).isEqualTo(every15(660, 780));
    }

    @Test
    void longerDay() throws Exception {
        Master m = master();
        special(m, "2026-12-25", "10:00", "20:00", "");
        assertThat(slots(m, "2026-12-25")).isEqualTo(every15(600, 1140));
        assertThat(book(m, body(m, "2026-12-25T19:00")).getResponse().getStatus()).isEqualTo(201);
    }

    @Test
    void nonWorkingWeekdayIsOpenedWithAndWithoutABreak() throws Exception {
        Master m = master();
        jdbc.update("DELETE FROM working_days WHERE business_id = ? AND weekday = 7", m.business());
        assertThat(slots(m, "2026-12-27")).isEmpty();

        special(m, "2026-12-27", "11:00", "15:00", "");
        assertThat(slots(m, "2026-12-27")).isEqualTo(every15(660, 840)).hasSize(13);
        special(m, "2026-12-27", "11:00", "15:00", pause("12:00", "13:00"));
        assertThat(slots(m, "2026-12-27")).startsWith("11:00", "13:00").isEqualTo(
                Stream.concat(Stream.of("11:00"), every15(780, 840).stream()).toList());
        assertThat(slots(m, "2027-01-03")).as("the next Sunday").isEmpty();
    }

    @Test
    void singleDateDayOffIsReplacedAndTheWeekCanChange() throws Exception {
        Master m = master();
        jdbc.update("INSERT INTO days_off (id, business_id, start_date, end_date) VALUES (?, ?, '2026-12-24', '2026-12-24')",
                UUID.randomUUID(), m.business());
        assertThat(slots(m, THURSDAY)).isEmpty();
        special(m, THURSDAY, "12:00", "14:00", "");
        assertThat(slots(m, THURSDAY)).isEqualTo(every15(720, 780));

        as(m, put("/v1/me/working-hours").contentType(MediaType.APPLICATION_JSON).content("{\"days\":[{\"weekday\":4,"
                + "\"isWorking\":true,\"start\":\"09:00\",\"end\":\"21:00\",\"breaks\":[]}]}"), 200);

        assertThat(slots(m, THURSDAY)).isEqualTo(every15(720, 780));
        assertThat(slots(m, "2026-12-31")).isEqualTo(every15(540, 1200));
    }

    @Test
    void todayEndsEarlier() throws Exception {
        Master m = master();
        clock.startAt(baku("2026-12-22T15:59")); // the clock runs: at 16:00:00.1 the slot 17:00 is already too close
        assertThat(slots(m, "2026-12-22")).containsExactly("17:00");

        special(m, "2026-12-22", "10:00", "17:00", "");
        assertThat(slots(m, "2026-12-22")).isEmpty();
        error(book(m, body(m, "2026-12-22T17:00")), 409, "SLOT_UNAVAILABLE");
        special(m, "2026-12-22", "10:00", "19:00", "");
        assertThat(slots(m, "2026-12-22")).isEqualTo(every15(1020, 1080));
    }

    /** D-80: yesterday 23:00–23:45 with buffer 30 blocks a special day that starts at 00:00 until 00:15. */
    @Test
    void bufferOfYesterdayBlocksTheStartOfASpecialDay() throws Exception {
        Master m = master();
        jdbc.update("UPDATE businesses SET buffer_minutes = 30 WHERE id = ?", m.business());
        seed(m.business(), hasher.hash(phone()), null, null, baku("2026-12-20T10:00"), baku("2026-12-23T23:00"));
        jdbc.update("UPDATE appointments SET duration_minutes = 45, ends_at = ? WHERE business_id = ?",
                Timestamp.from(baku("2026-12-23T23:45")), m.business());

        special(m, THURSDAY, "00:00", "02:00", "");

        assertThat(slots(m, THURSDAY)).isEqualTo(every15(15, 60));
    }

    @Test
    void timeThatDisappearedAfterTheClientLoadedSlotsIsUnavailable() throws Exception {
        Master m = master();
        assertThat(slots(m, THURSDAY)).contains("17:00", "13:00");

        special(m, THURSDAY, "10:00", "17:00", pause("13:00", "15:00"));

        error(book(m, body(m, "2026-12-24T17:00")), 409, "SLOT_UNAVAILABLE");
        error(book(m, body(m, "2026-12-24T13:00")), 409, "SLOT_UNAVAILABLE");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
        assertThat(book(m, body(m, "2026-12-24T16:00")).getResponse().getStatus()).isEqualTo(201);
    }

    @Test
    void publicResponsesDoNotRevealTheSpecialDay() throws Exception {
        Master m = master();
        String profile = profileBody(m);
        special(m, THURSDAY, "10:00", "12:30", pause("11:15", "11:30"));

        assertThat(profileBody(m)).isEqualTo(profile);
        var json = JSON.readTree(slotsBody(m, THURSDAY));
        assertThat(json.path("days").get(0).fieldNames()).toIterable().containsExactlyInAnyOrder("date", "slots");
        assertThat(json.path("days").get(0).path("slots").get(0).fieldNames()).toIterable()
                .containsExactlyInAnyOrder("startsAt", "localTime");
        assertThat(json.toString()).doesNotContain("12:30", "11:15", "break", "special");
    }

    private String profileBody(Master m) throws Exception {
        return mvc.perform(get("/v1/public/masters/" + m.slug()).with(r -> {
            r.setRemoteAddr(randomIp());
            return r;
        })).andReturn().getResponse().getContentAsString();
    }
}
