package app.sheasy.schedule;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.LocalTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** PROFILE-03 rule 11: effective intervals = working period minus breaks. */
class ScheduleServiceTest {

    private static final UUID BUSINESS = UUID.randomUUID();

    private final WorkingHoursRepository repository = mock(WorkingHoursRepository.class);
    private final ScheduleService service = new ScheduleService(repository);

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
}
