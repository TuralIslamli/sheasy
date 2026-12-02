package app.sheasy.appointments.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.common.error.ApiException;
import app.sheasy.config.TimeConfig;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.time.zone.ZoneRules;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;

/** QA: exact boundaries of APPT-01 rules 3 and 4 with a fixed {@code now}, and Asia/Baku without daylight saving. */
class AppointmentRequestBoundaryTest {

    private static final Instant NOW = Instant.parse("2026-12-02T08:00:00Z");

    private static CreateAppointmentRequest request() {
        CreateAppointmentRequest request = new CreateAppointmentRequest();
        CreateAppointmentRequest.NewClientInput client = new CreateAppointmentRequest.NewClientInput();
        client.setName("Aysel");
        request.setClient(client);
        request.setServiceName("Manikür");
        request.setDurationMinutes(60);
        request.setStartsAt(NOW.plus(Duration.ofDays(1)).atOffset(ZoneOffset.UTC));
        return request;
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, String>> fields(CreateAppointmentRequest request) {
        try {
            request.toNew(NOW);
        } catch (ApiException e) {
            return (List<Map<String, String>>) e.details().get("fields");
        }
        throw new AssertionError("expected 400 VALIDATION_ERROR");
    }

    @ParameterizedTest
    @ValueSource(ints = {5, 10, 715, 720})
    void durationFromFiveToSevenHundredTwentyInStepsOfFiveIsAccepted(int minutes) {
        CreateAppointmentRequest request = request();
        request.setDurationMinutes(minutes);

        assertThat(request.toNew(NOW).durationMinutes()).isEqualTo(minutes);
    }

    @ParameterizedTest
    @CsvSource({"4,min", "0,min", "-5,min", "7,format", "721,max", "725,max"})
    void durationOutsideTheRangeOrOffTheStepIsRejected(int minutes, String code) {
        CreateAppointmentRequest request = request();
        request.setDurationMinutes(minutes);

        assertThat(fields(request)).containsExactly(Map.of("field", "durationMinutes", "code", code));
    }

    @ParameterizedTest
    @CsvSource({"0,0.00", "0.5,0.50", "10000,10000.00", "10000.0,10000.00", "10000.00,10000.00", "9999.99,9999.99"})
    void priceFromZeroToTenThousandIsAcceptedWithTwoDecimals(String sent, String stored) {
        CreateAppointmentRequest request = request();
        request.setPriceAmount(sent);

        assertThat(request.toNew(NOW).priceAmount()).hasToString(stored);
    }

    @ParameterizedTest
    @CsvSource({"10000.01,max", "10000.1,max", "99999,max", "100000,pattern", "-0.01,pattern", "1e3,pattern"})
    void priceAboveTenThousandOrNotMoneyIsRejected(String sent, String code) {
        CreateAppointmentRequest request = request();
        request.setPriceAmount(sent);

        assertThat(fields(request)).containsExactly(Map.of("field", "priceAmount", "code", code));
    }

    @Test
    void notesOfFiveHundredCharactersAreAcceptedEvenAsEmojiAndOneMoreIsNot() {
        CreateAppointmentRequest request = request();
        request.setNotes("💅".repeat(500)); // 1000 UTF-16 units, 500 characters
        assertThat(request.toNew(NOW).notes()).hasSize(1000);

        request.setNotes("ə".repeat(501));
        assertThat(fields(request)).containsExactly(Map.of("field", "notes", "code", "too_long"));
    }

    @Test
    void startsAtExactlyAYearAheadOrBackIsAcceptedAndFiveMinutesMoreIsNot() {
        Instant ahead = NOW.plus(Duration.ofDays(365));
        Instant back = NOW.minus(Duration.ofDays(365));
        CreateAppointmentRequest request = request();

        request.setStartsAt(ahead.atOffset(ZoneOffset.UTC));
        assertThat(request.toNew(NOW).startsAt()).isEqualTo(ahead);
        request.setStartsAt(back.atOffset(ZoneOffset.ofHours(4)));
        assertThat(request.toNew(NOW).startsAt()).isEqualTo(back);

        request.setStartsAt(ahead.plus(Duration.ofMinutes(5)).atOffset(ZoneOffset.UTC));
        assertThat(fields(request)).containsExactly(Map.of("field", "startsAt", "code", "max"));
        request.setStartsAt(back.minus(Duration.ofMinutes(5)).atOffset(ZoneOffset.UTC));
        assertThat(fields(request)).containsExactly(Map.of("field", "startsAt", "code", "min"));
    }

    @Test
    void theUpdateUsesTheSameBoundaries() {
        UpdateAppointmentRequest edit = new UpdateAppointmentRequest();
        edit.setDurationMinutes(720);
        edit.setPriceAmount("10000");
        edit.setStartsAt(NOW.plus(Duration.ofDays(365)).atOffset(ZoneOffset.UTC));
        edit.setNotes("n".repeat(500));
        assertThat(edit.toChanges(NOW).durationMinutes()).isEqualTo(720);

        edit.setDurationMinutes(725);
        edit.setPriceAmount("10000.01");
        edit.setStartsAt(NOW.plus(Duration.ofDays(365)).plus(Duration.ofMinutes(5)).atOffset(ZoneOffset.UTC));
        edit.setNotes("n".repeat(501));
        assertThatThrownBy(() -> edit.toChanges(NOW)).isInstanceOfSatisfying(ApiException.class, e ->
                assertThat(e.details().get("fields").toString()).contains("durationMinutes", "priceAmount", "startsAt", "notes"));
    }

    @Test
    void asiaBakuHasNoDaylightSavingSince2016SoEveryLocalDayIsTwentyFourHoursAtPlusFour() {
        ZoneRules rules = TimeConfig.BUSINESS_ZONE.getRules();

        assertThat(rules.nextTransition(Instant.parse("2016-11-01T00:00:00Z"))).isNull();
        for (LocalDate day = LocalDate.of(2026, 1, 1); day.isBefore(LocalDate.of(2029, 1, 1)); day = day.plusDays(1)) {
            Instant start = day.atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant();
            assertThat(rules.getOffset(start)).isEqualTo(ZoneOffset.ofHours(4));
            assertThat(Duration.between(start, day.plusDays(1).atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant())).isEqualTo(Duration.ofHours(24));
        }
    }
}
