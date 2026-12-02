package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.appointments.BusyTime;
import app.sheasy.config.TimeConfig;
import app.sheasy.schedule.TimeRange;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;

/**
 * QA boundaries of release-1 §6.12 on the pure step of {@link SlotEngine#free} (Idrak, BOOKING-01). Every "now" is a
 * fixed Baku time; nothing depends on the real clock.
 */
class SlotEngineQaBoundaryTest {

    private static final LocalDate WEDNESDAY = LocalDate.parse("2026-12-02");
    private static final Instant MONDAY_NOON = baku("2026-11-30T12:00");

    @Test
    void leadTimeIsInclusiveAtExactly60MinutesAndExcludesAt59() {
        List<TimeRange> hours = List.of(r("10:00", "12:00"));
        assertThat(slots(WEDNESDAY, baku("2026-12-02T09:00"), 30, 0, hours)).startsWith("10:00").hasSize(7);
        assertThat(slots(WEDNESDAY, baku("2026-12-02T09:01"), 30, 0, hours)).startsWith("10:15").hasSize(6);
        assertThat(slots(WEDNESDAY, baku("2026-12-02T09:00:01"), 30, 0, hours)).as("one second late").startsWith("10:15");
    }

    @Test
    void lastHorizonDateIsTodayPlus30AndTheNextOneIsEmpty() {
        List<TimeRange> hours = List.of(r("10:00", "12:00"));
        assertThat(slots(LocalDate.parse("2026-12-30"), MONDAY_NOON, 30, 0, hours)).hasSize(7);
        assertThat(slots(LocalDate.parse("2026-12-31"), MONDAY_NOON, 30, 0, hours)).isEmpty();
        // At 23:59 Baku today is still 2026-11-30; one minute later the horizon moves by one date.
        assertThat(slots(LocalDate.parse("2026-12-31"), baku("2026-11-30T23:59"), 30, 0, hours)).isEmpty();
        assertThat(slots(LocalDate.parse("2026-12-31"), baku("2026-12-01T00:00"), 30, 0, hours)).hasSize(7);
    }

    @Test
    void serviceLongerThanTheFreeWindowIsNotOffered() {
        // 45-minute gap 11:45–12:30 between two appointments; the 60-minute service fits only before and after.
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 0, List.of(r("10:00", "14:00")),
                busy("11:00", "11:45"), busy("12:30", "13:00"))).containsExactly("10:00", "13:00");
        // Service longer than the whole interval.
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 0, List.of(r("10:00", "10:45")))).isEmpty();
    }

    @Test
    void buffer30BetweenTwoAppointmentsLeavesExactlyOneSlotInATwoHourGap() {
        // Gap 12:00–14:00 = 30 + 60 + 30: only 12:30 fits; after 15:00 + 30 → 15:30 … 17:00.
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 30, List.of(r("10:00", "18:00")), busy("11:00", "12:00"), busy("14:00", "15:00")))
                .containsExactlyElementsOf(concat(List.of("12:30"), grid("15:30", "17:00"))).hasSize(8);
    }

    @Test
    void service480MinutesFitsOnlyAnExactEightHourDay() {
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 480, 0, List.of(r("10:00", "18:00")))).containsExactly("10:00");
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 480, 0, List.of(r("10:00", "17:45")))).isEmpty();
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 480, 0, List.of(r("10:00", "13:00"), r("14:00", "19:00")))).as("never across a break")
                .isEmpty();
    }

    @Test
    void breakAtTheJunctionWithAnAppointmentGetsNoBufferButTheAppointmentDoes() {
        // Appointment 12:00–13:00 right before the break 13:00–14:00, buffer 30: after the break 14:00 is free
        // (14:00 ≥ 13:00 + 30), before it the service must end by 11:30.
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 30, List.of(r("10:00", "13:00"), r("14:00", "16:00")), busy("12:00", "13:00")))
                .containsExactlyElementsOf(concat(grid("10:00", "10:30"), grid("14:00", "15:00")));
        // Breaks at the very start and the very end of the working period (effective 10:30–13:00).
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 0, List.of(r("10:30", "13:00")))).containsExactlyElementsOf(grid("10:30", "12:00"));
    }

    @Test
    void workingDayEndingAt2345() {
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 0, List.of(r("22:00", "23:45")))).containsExactly("22:00", "22:15", "22:30", "22:45");
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 15, 0, List.of(r("23:00", "23:45")))).containsExactly("23:00", "23:15", "23:30");
    }

    @Test
    void todayAfterTheEndOfTheWorkingDayIsEmpty() {
        List<TimeRange> hours = List.of(r("10:00", "19:00"));
        assertThat(slots(WEDNESDAY, baku("2026-12-02T19:30"), 30, 0, hours)).isEmpty();
        assertThat(slots(WEDNESDAY, baku("2026-12-02T18:00"), 30, 0, hours)).as("18:30 + 60 lead > 18:30").isEmpty();
        assertThat(slots(WEDNESDAY, baku("2026-12-02T17:30"), 30, 0, hours)).containsExactly("18:30");
    }

    @Test
    void at2359BakuTodayIsEmptyAndTheLeadTimeCrossesMidnight() {
        Instant lateEvening = baku("2026-12-02T23:59");
        assertThat(slots(WEDNESDAY, lateEvening, 15, 0, List.of(r("10:00", "23:45")))).isEmpty();
        // Tomorrow 00:00–03:00: earliest start is 00:59, so the first slot is 01:00.
        assertThat(slots(WEDNESDAY.plusDays(1), lateEvening, 30, 0, List.of(r("00:00", "03:00"))))
                .containsExactlyElementsOf(grid("01:00", "02:30"));
        assertThat(SlotEngine.today(lateEvening)).as("19:59 UTC is still the Baku date").isEqualTo(WEDNESDAY);
        assertThat(SlotEngine.today(baku("2026-12-03T00:30"))).as("20:30 UTC of 12-02 is already 12-03 in Baku")
                .isEqualTo(WEDNESDAY.plusDays(1));
    }

    @Test
    void typicalDay10To19WithBreak13To14AndOneHourServiceHas26Slots() {
        // Step 15 min, not 60: 10:00 … 12:00 (9) and 14:00 … 18:00 (17).
        assertThat(slots(WEDNESDAY, MONDAY_NOON, 60, 0, List.of(r("10:00", "13:00"), r("14:00", "19:00"))))
                .containsExactlyElementsOf(concat(grid("10:00", "12:00"), grid("14:00", "18:00"))).hasSize(26);
    }

    // ───────────── helpers ─────────────

    private static List<String> slots(LocalDate date, Instant now, int duration, int buffer, List<TimeRange> intervals,
                                      BusyTime... busy) {
        return SlotEngine.free(date, intervals, duration, buffer, List.of(busy), now).stream()
                .map(t -> LocalTime.ofInstant(t, TimeConfig.BUSINESS_ZONE).toString()).toList();
    }

    private static BusyTime busy(String start, String end) {
        return new BusyTime(baku("2026-12-02T" + start), baku("2026-12-02T" + end));
    }

    private static TimeRange r(String start, String end) {
        return new TimeRange(LocalTime.parse(start), LocalTime.parse(end));
    }

    private static List<String> grid(String first, String last) {
        List<String> times = new ArrayList<>();
        for (LocalTime t = LocalTime.parse(first); !t.isAfter(LocalTime.parse(last)); t = t.plus(Duration.ofMinutes(15))) {
            times.add(t.toString());
        }
        return times;
    }

    private static List<String> concat(List<String> a, List<String> b) {
        List<String> all = new ArrayList<>(a);
        all.addAll(b);
        return all;
    }

    private static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }
}
