package app.sheasy.schedule.api;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.clients.AppointmentView;
import app.sheasy.schedule.DayOffChanges;
import app.sheasy.schedule.DayOffView;
import app.sheasy.schedule.ScheduleConflicts;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** Objects that carry a day-off label or a client's name or phone never print them through {@code toString()}. */
class SchedulePiiToStringTest {

    private static final String LABEL = "Qzxlabelmarker";
    private static final String NAME = "Qzxnamemarker";
    private static final String PHONE = "+994557771234";
    private static final Instant NOW = Instant.parse("2026-12-02T08:00:00Z");
    private static final LocalDate DAY = LocalDate.parse("2026-12-20");

    private static void assertNoPii(Object value) {
        assertThat(value.toString()).doesNotContain(LABEL, NAME, PHONE, "557771234");
    }

    @Test
    void dayOffObjects() {
        CreateDayOffRequest create = new CreateDayOffRequest();
        create.setStartDate("2026-12-20");
        create.setEndDate("2026-12-21");
        create.setLabel(LABEL);
        UpdateDayOffRequest update = new UpdateDayOffRequest();
        update.setLabel(LABEL);
        DayOffChanges changes = create.toChanges(true);
        DayOffView view = new DayOffView(UUID.randomUUID(), DAY, DAY, LABEL, NOW, NOW);
        DayOffResponse response = DayOffResponse.of(view);

        assertThat(changes.label()).isEqualTo(LABEL); // the marker really is inside the objects
        assertThat(response.label()).isEqualTo(LABEL);
        assertNoPii(create);
        assertNoPii(update);
        assertNoPii(changes);
        assertNoPii(update.toChanges(false));
        assertNoPii(view);
        assertNoPii(response);
        assertNoPii(new DayOffResponse.ListResponse(List.of(response)));
    }

    @Test
    void conflictObjects() {
        AppointmentView appointment = new AppointmentView(UUID.randomUUID(), UUID.randomUUID(), NAME, PHONE, null, "Manikür", 60,
                new BigDecimal("30.00"), NOW, NOW.plusSeconds(3600), "scheduled", "manual", null, null, NOW, NOW);
        ScheduleConflicts.Conflict conflict = new ScheduleConflicts.Conflict(appointment, "day_off");
        ScheduleConflicts conflicts = new ScheduleConflicts(DAY, DAY, 1, List.of(conflict));
        ScheduleConflictsResponse response = ScheduleConflictsResponse.of(conflicts);

        assertThat(response.items().get(0).client().name()).isEqualTo(NAME);
        assertNoPii(conflict);
        assertNoPii(conflicts);
        assertNoPii(response);
        assertNoPii(response.items().get(0));
    }
}
