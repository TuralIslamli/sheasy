package app.sheasy.schedule;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** PROFILE-03 rule 11: weekly intervals = working period minus breaks; PROFILE-05 rule 11: a day off empties a date. */
class ScheduleServiceTest {

    private static final UUID BUSINESS = UUID.randomUUID();

    private final WorkingHoursRepository repository = mock(WorkingHoursRepository.class);
    private final DayOffRepository daysOff = mock(DayOffRepository.class);
    private final ScheduleService service = new ScheduleService(repository, daysOff, mock(SpecialDayRepository.class));

    private static LocalTime t(String time) {
        return LocalTime.parse(time);
    }

    private static TimeRange range(String start, String end) {
        return new TimeRange(t(start), t(end));
    }

    @Test
    void weeklyIntervalsSplitTheWorkingPeriodAtEveryBreak() {
        when(repository.findDay(BUSINESS, 1)).thenReturn(Optional.of(new DaySchedule(1, t("10:00"), t("19:00"),
                List.of(range("13:00", "14:00"), range("16:00", "16:30")))));

        assertThat(service.weeklyIntervals(BUSINESS, 1))
                .containsExactly(range("10:00", "13:00"), range("14:00", "16:00"), range("16:30", "19:00"));
    }

    @Test
    void dayWithoutBreaksIsOneInterval() {
        when(repository.findDay(BUSINESS, 2)).thenReturn(Optional.of(new DaySchedule(2, t("09:15"), t("17:45"), List.of())));

        assertThat(service.weeklyIntervals(BUSINESS, 2)).containsExactly(range("09:15", "17:45"));
    }

    @Test
    void touchingBreaksProduceNoEmptyInterval() {
        when(repository.findDay(BUSINESS, 3)).thenReturn(Optional.of(new DaySchedule(3, t("10:00"), t("19:00"),
                List.of(range("13:00", "14:00"), range("14:00", "14:30")))));

        assertThat(service.weeklyIntervals(BUSINESS, 3)).containsExactly(range("10:00", "13:00"), range("14:30", "19:00"));
    }

    @Test
    void nonWorkingWeekdayHasNoIntervals() {
        when(repository.findDay(BUSINESS, 7)).thenReturn(Optional.empty());

        assertThat(service.weeklyIntervals(BUSINESS, 7)).isEmpty();
    }

    @Test
    void weekdayOutsideOneToSevenIsRejected() {
        assertThatThrownBy(() -> service.weeklyIntervals(BUSINESS, 0)).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> service.weeklyIntervals(BUSINESS, 8)).isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void effectiveIntervalsAreEmptyInsideADayOffAndWeeklyAroundIt() {
        // Day off Mon 2026-12-21 .. Wed 2026-12-23; every weekday has the rule 11 vector of PROFILE-03.
        LocalDate first = LocalDate.parse("2026-12-21");
        LocalDate last = LocalDate.parse("2026-12-23");
        for (int weekday = 1; weekday <= 7; weekday++) {
            when(repository.findDay(BUSINESS, weekday)).thenReturn(Optional.of(new DaySchedule(weekday, t("10:00"), t("19:00"),
                    List.of(range("13:00", "14:00"), range("16:00", "16:30")))));
        }
        for (LocalDate date = first.minusDays(1); !date.isAfter(last.plusDays(1)); date = date.plusDays(1)) {
            when(daysOff.covers(BUSINESS, date)).thenReturn(!date.isBefore(first) && !date.isAfter(last));
        }

        for (LocalDate date = first; !date.isAfter(last); date = date.plusDays(1)) {
            assertThat(service.effectiveIntervals(BUSINESS, date)).as(date.toString()).isEmpty();
        }
        assertThat(service.effectiveIntervals(BUSINESS, first.minusDays(1)))
                .containsExactly(range("10:00", "13:00"), range("14:00", "16:00"), range("16:30", "19:00"));
        assertThat(service.effectiveIntervals(BUSINESS, last.plusDays(1)))
                .containsExactly(range("10:00", "13:00"), range("14:00", "16:00"), range("16:30", "19:00"));
    }

    @Test
    void effectiveIntervalsUseTheWeekdayOfTheDate() {
        // 2026-12-27 is a Sunday (weekday 7), non-working.
        when(repository.findDay(BUSINESS, 7)).thenReturn(Optional.empty());

        assertThat(service.effectiveIntervals(BUSINESS, LocalDate.parse("2026-12-27"))).isEmpty();
    }

    @Test
    void rangeGivesEveryDateWithDaysOffAndNonWorkingWeekdaysEmpty() {
        // BOOKING-01 V9, V13, V14: Wednesday 2026-12-02; Thursday is not a working day.
        when(repository.findWeek(BUSINESS)).thenReturn(List.of(
                new DaySchedule(1, t("10:00"), t("12:00"), List.of()),
                new DaySchedule(2, t("10:00"), t("12:00"), List.of()),
                new DaySchedule(3, t("10:00"), t("18:00"), List.of(range("13:00", "14:00")))));
        LocalDate from = LocalDate.parse("2026-11-30");
        when(daysOff.listCurrent(BUSINESS, from)).thenReturn(List.of(dayOff("2026-11-28", "2026-11-30")));

        var result = service.effectiveIntervals(BUSINESS, from, LocalDate.parse("2026-12-03"));

        assertThat(result.keySet()).containsExactly(from, from.plusDays(1), from.plusDays(2), from.plusDays(3));
        assertThat(result.get(from)).as("inside a day off").isEmpty();
        assertThat(result.get(from.plusDays(1))).as("day off ended the day before").containsExactly(range("10:00", "12:00"));
        assertThat(result.get(from.plusDays(2))).containsExactly(range("10:00", "13:00"), range("14:00", "18:00"));
        assertThat(result.get(from.plusDays(3))).as("non-working weekday").isEmpty();
    }

    @Test
    void rangeDayOffBoundsAreInclusive() {
        when(repository.findWeek(BUSINESS)).thenReturn(List.of(new DaySchedule(3, t("10:00"), t("12:00"), List.of()),
                new DaySchedule(4, t("10:00"), t("12:00"), List.of())));
        LocalDate wednesday = LocalDate.parse("2026-12-02");
        when(daysOff.listCurrent(BUSINESS, wednesday)).thenReturn(List.of(dayOff("2026-12-01", "2026-12-02")));

        var result = service.effectiveIntervals(BUSINESS, wednesday, wednesday.plusDays(1));

        assertThat(result.get(wednesday)).isEmpty();
        assertThat(result.get(wednesday.plusDays(1))).containsExactly(range("10:00", "12:00"));
    }

    private static DayOffView dayOff(String start, String end) {
        return new DayOffView(UUID.randomUUID(), LocalDate.parse(start), LocalDate.parse(end), "Məzuniyyət", Instant.EPOCH, Instant.EPOCH);
    }
}
