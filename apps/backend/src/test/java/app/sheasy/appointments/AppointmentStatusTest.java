package app.sheasy.appointments;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.Map;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.MethodSource;

/** APPT-01 rule 8: every pair of statuses, with the appointment started and not started yet. */
class AppointmentStatusTest {

    private static final String ALWAYS = "always";
    private static final String STARTED = "only if startsAt <= now";

    /** The matrix written out of the spec; a pair that is not here is never allowed. */
    private static final Map<String, String> ALLOWED = Map.of(
            "scheduled>completed", STARTED, "scheduled>no_show", STARTED, "scheduled>cancelled", ALWAYS,
            "completed>no_show", ALWAYS, "no_show>completed", ALWAYS,
            "completed>scheduled", ALWAYS, "no_show>scheduled", ALWAYS);

    static Stream<Arguments> pairs() {
        return Stream.of(AppointmentStatus.values()).flatMap(from -> Stream.of(AppointmentStatus.values())
                .filter(to -> to != from).flatMap(to -> Stream.of(Arguments.of(from, to, true), Arguments.of(from, to, false))));
    }

    @ParameterizedTest(name = "{0} -> {1}, started = {2}")
    @MethodSource("pairs")
    void matrixOfRule8(AppointmentStatus from, AppointmentStatus to, boolean started) {
        String rule = ALLOWED.get(from + ">" + to);
        boolean expected = ALWAYS.equals(rule) || STARTED.equals(rule) && started;

        assertThat(from.canMoveTo(to, started)).isEqualTo(expected);
    }

    @Test
    void thereAreFourStatusesWithTheWireNames() {
        assertThat(AppointmentStatus.values()).extracting(Enum::name).containsExactly("scheduled", "completed", "cancelled", "no_show");
    }
}
