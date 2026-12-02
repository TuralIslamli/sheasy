package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import app.sheasy.appointments.AppointmentService;
import app.sheasy.appointments.BusyTime;
import app.sheasy.config.TimeConfig;
import app.sheasy.schedule.ScheduleService;
import app.sheasy.schedule.TimeRange;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/**
 * BOOKING-01 test vectors V1–V15 (date = Wednesday 2026-12-02, now = 2026-11-30 12:00 Baku unless stated). Steps 2–3
 * (days off, non-working weekday) come from {@link ScheduleService#effectiveIntervals}; V9, V13 and V14 feed what it
 * returns for those cases (its own date logic is covered in ScheduleServiceTest and the API tests).
 */
class SlotEngineTest {

    private static final UUID BUSINESS = UUID.randomUUID();
    private static final LocalDate WEDNESDAY = LocalDate.parse("2026-12-02");
    private static final Instant NOW = baku("2026-11-30T12:00");

    private final ScheduleService schedule = mock(ScheduleService.class);
    private final AppointmentService appointments = mock(AppointmentService.class);
    private final SlotEngine engine = new SlotEngine(schedule, appointments);

    @Test
    void v1BufferAroundAnAppointment() {
        assertThat(slots(WEDNESDAY, NOW, 60, 15, List.of(r("10:00", "14:00")), busy("11:00", "12:00")))
                .containsExactly("12:15", "12:30", "12:45", "13:00");
    }

    @Test
    void v2NoBuffer() {
        assertThat(slots(WEDNESDAY, NOW, 60, 0, List.of(r("10:00", "14:00")), busy("11:00", "12:00")))
                .containsExactly("10:00", "12:00", "12:15", "12:30", "12:45", "13:00");
    }

    @Test
    void v3ServiceFitsInsideEachInterval() {
        assertThat(slots(WEDNESDAY, NOW, 90, 0, List.of(r("10:00", "13:00"), r("14:00", "18:00"))))
                .containsExactlyElementsOf(concat(grid("10:00", "11:30"), grid("14:00", "16:30")))
                .hasSize(18);
    }

    @Test
    void v4LeadTimeOf60Minutes() {
        assertThat(slots(WEDNESDAY, baku("2026-12-02T10:20"), 30, 0, List.of(r("10:00", "14:00"))))
                .containsExactlyElementsOf(grid("11:30", "13:30")).hasSize(9);
    }

    @Test
    void v5ManualAppointmentOutsideWorkingHoursBlocks() {
        assertThat(slots(WEDNESDAY, NOW, 30, 0, List.of(r("10:00", "12:00")), busy("09:00", "10:30")))
                .containsExactly("10:30", "10:45", "11:00", "11:15", "11:30");
    }

    @Test
    void v6CancelledAppointmentIsNotBlocking() {
        // AppointmentService.busy excludes cancelled appointments (status <> 'cancelled', API test V6 below the engine).
        assertThat(slots(WEDNESDAY, NOW, 30, 0, List.of(r("10:00", "12:00")))).containsExactlyElementsOf(grid("10:00", "11:30"))
                .hasSize(7);
    }

    @Test
    void v7BufferOnBothSides() {
        assertThat(slots(WEDNESDAY, NOW, 30, 30, List.of(r("12:00", "15:00")), busy("12:00", "12:40")))
                .containsExactlyElementsOf(grid("13:15", "14:30")).hasSize(6);
    }

    @Test
    void v8LongService() {
        assertThat(slots(WEDNESDAY, NOW, 480, 0, List.of(r("10:00", "19:00"))))
                .containsExactly("10:00", "10:15", "10:30", "10:45", "11:00");
    }

    @Test
    void v9NonWorkingWeekday() {
        assertThat(slots(WEDNESDAY, NOW, 30, 0, List.of())).isEmpty();
    }

    @Test
    void v10BeyondTheHorizonIsEmptyAndNotQueried() {
        LocalDate date = LocalDate.parse("2026-11-30").plusDays(31);
        Map<LocalDate, List<Instant>> result = engine.freeSlots(BUSINESS, 30, 0, date, date, NOW);
        assertThat(result).containsOnlyKeys(date);
        assertThat(result.get(date)).isEmpty();
        verifyNoInteractions(schedule, appointments);
        // The pure step 1 as well, should a caller pass intervals for such a date.
        assertThat(SlotEngine.free(date, List.of(r("10:00", "12:00")), 30, 0, List.of(), NOW)).isEmpty();
        assertThat(SlotEngine.free(date.minusDays(1), List.of(r("10:00", "12:00")), 30, 0, List.of(), NOW)).hasSize(7);
    }

    @Test
    void v11ServiceNeverSpansABreak() {
        assertThat(slots(WEDNESDAY, NOW, 60, 0, List.of(r("10:00", "13:00"), r("14:00", "18:00"))))
                .containsExactlyElementsOf(concat(grid("10:00", "12:00"), grid("14:00", "17:00"))).hasSize(22);
    }

    @Test
    void v12NoBufferAroundBreaks() {
        assertThat(slots(WEDNESDAY, NOW, 60, 30, List.of(r("10:00", "13:00"), r("14:00", "18:00")), busy("14:00", "15:00")))
                .containsExactlyElementsOf(concat(grid("10:00", "12:00"), grid("15:30", "17:00"))).hasSize(16);
    }

    @Test
    void v13DayOffCoveringTheDate() {
        assertThat(slots(WEDNESDAY, NOW, 30, 0, List.of())).isEmpty();
    }

    @Test
    void v14DayOffEndingTheDayBefore() {
        assertThat(slots(WEDNESDAY, NOW, 30, 0, List.of(r("10:00", "12:00")))).containsExactlyElementsOf(grid("10:00", "11:30"))
                .hasSize(7);
    }

    @Test
    void v15ShortBreakSplitsALongService() {
        assertThat(slots(WEDNESDAY, NOW, 120, 0, List.of(r("10:00", "12:00"), r("12:15", "14:00")))).containsExactly("10:00");
    }

    @Test
    void appointmentOfAnotherDayBlocksThroughItsBuffer() {
        // D-80: step 4 takes appointments that intersect the day together with the buffer.
        BusyTime previousEvening = new BusyTime(baku("2026-12-01T23:00"), baku("2026-12-01T23:50"));
        assertThat(SlotEngine.free(WEDNESDAY, List.of(r("00:00", "01:00")), 30, 30, List.of(previousEvening), NOW))
                .extracting(SlotEngineTest::local).as("busy until 00:20").containsExactly("00:30");
        assertThat(SlotEngine.free(WEDNESDAY, List.of(r("00:00", "01:00")), 30, 0, List.of(previousEvening), NOW))
                .extracting(SlotEngineTest::local).as("no buffer").containsExactly("00:00", "00:15", "00:30");
        BusyTime nextMorning = new BusyTime(baku("2026-12-03T00:10"), baku("2026-12-03T00:40"));
        assertThat(SlotEngine.free(WEDNESDAY, List.of(r("23:00", "23:59")), 15, 30, List.of(nextMorning), NOW))
                .extracting(SlotEngineTest::local).as("next day appointment, buffer 30").containsExactly("23:00", "23:15");
    }

    @Test
    void appointmentsAreReadWithTheBufferAroundTheRange() {
        LocalDate from = LocalDate.parse("2026-12-02");
        when(schedule.effectiveIntervals(eq(BUSINESS), eq(from), eq(from))).thenReturn(Map.of(from, List.of(r("00:00", "01:00"))));
        when(appointments.busy(eq(BUSINESS), any(), any())).thenReturn(List.of());

        engine.freeSlots(BUSINESS, 30, 30, from, from, NOW);

        org.mockito.Mockito.verify(appointments).busy(BUSINESS, baku("2026-12-01T23:30"), baku("2026-12-03T00:30"));
    }

    @Test
    void everyDateOfTheRangeIsAKeyInOrder() {
        LocalDate from = LocalDate.parse("2026-12-02");
        LocalDate to = from.plusDays(6);
        when(schedule.effectiveIntervals(eq(BUSINESS), eq(from), eq(to))).thenReturn(Map.of(from, List.of(r("10:00", "11:00"))));
        when(appointments.busy(eq(BUSINESS), any(), any())).thenReturn(List.of());

        Map<LocalDate, List<Instant>> result = engine.freeSlots(BUSINESS, 30, 0, from, to, NOW);

        assertThat(result.keySet()).containsExactlyElementsOf(from.datesUntil(to.plusDays(1)).toList());
        assertThat(result.get(from)).containsExactly(baku("2026-12-02T10:00"), baku("2026-12-02T10:15"), baku("2026-12-02T10:30"));
        assertThat(baku("2026-12-02T10:00")).isEqualTo(Instant.parse("2026-12-02T06:00:00Z"));
    }

    @Test
    void lastRepresentableDatesDoNotOverflow() {
        LocalDate to = LocalDate.parse("9999-12-31");
        assertThat(engine.freeSlots(BUSINESS, 30, 0, to.minusDays(6), to, NOW)).hasSize(7).allSatisfy((date, slots) ->
                assertThat(slots).isEmpty());
    }

    // ───────────── helpers ─────────────

    private List<String> slots(LocalDate date, Instant now, int duration, int buffer, List<TimeRange> intervals, BusyTime... busy) {
        when(schedule.effectiveIntervals(BUSINESS, date, date)).thenReturn(Map.of(date, intervals));
        // D-80: the read range is the day widened by the buffer on both sides.
        Duration b = Duration.ofMinutes(buffer);
        when(appointments.busy(BUSINESS, date.atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant().minus(b),
                date.plusDays(1).atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant().plus(b))).thenReturn(List.of(busy));
        return engine.freeSlots(BUSINESS, duration, buffer, date, date, now).get(date).stream().map(SlotEngineTest::local).toList();
    }

    private static BusyTime busy(String start, String end) {
        return new BusyTime(baku("2026-12-02T" + start), baku("2026-12-02T" + end));
    }

    private static TimeRange r(String start, String end) {
        return new TimeRange(LocalTime.parse(start), LocalTime.parse(end));
    }

    /** {@code first, first + 15, …, last}. */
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

    private static String local(Instant instant) {
        return LocalTime.ofInstant(instant, TimeConfig.BUSINESS_ZONE).toString();
    }

    private static Instant baku(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(TimeConfig.BUSINESS_ZONE).toInstant();
    }
}
