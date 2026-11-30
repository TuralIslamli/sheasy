package app.sheasy.schedule;

import static app.sheasy.schedule.WorkingHoursApiTest.day;
import static app.sheasy.schedule.WorkingHoursApiTest.pause;
import static app.sheasy.schedule.WorkingHoursApiTest.week;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.time.LocalTime;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;

/** PROFILE-03 boundary cases added by QA (Idrak): accepted extremes of the grid and of the break rules, wrong JSON types. */
class WorkingHoursBoundaryTest extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    @Autowired
    ScheduleService scheduleService;

    UUID business;
    String token;

    @BeforeEach
    void master() {
        UUID user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
    }

    MvcResult save(String body) throws Exception {
        return mvc.perform(put("/v1/me/working-hours").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    JsonNode ok(MvcResult result) throws Exception {
        String body = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(body).isEqualTo(200);
        return SpecSchemaContract.assertConforms("WorkingHours", body);
    }

    @Test
    void wholeDayFromMidnightTo2345IsAccepted() throws Exception {
        JsonNode monday = ok(save(week(day(1, "00:00", "23:45")))).path("days").get(0);

        assertThat(monday.path("start").asText()).isEqualTo("00:00");
        assertThat(monday.path("end").asText()).isEqualTo("23:45");
    }

    @Test
    void breaksOneGridStepInsideTheWorkingPeriodAreAccepted() throws Exception {
        JsonNode breaks = ok(save(week(day(1, "10:00", "19:00", pause("18:30", "18:45"), pause("10:15", "10:30")))))
                .path("days").get(0).path("breaks");

        assertThat(breaks.toString())
                .isEqualTo("[{\"start\":\"10:15\",\"end\":\"10:30\"},{\"start\":\"18:30\",\"end\":\"18:45\"}]");
    }

    @Test
    void threeTouchingBreaksAreStoredSeparatelyAndLeaveTwoIntervals() throws Exception {
        ok(save(week(day(2, "10:00", "19:00", pause("13:00", "13:30"), pause("13:30", "14:00"), pause("14:00", "14:15")))));

        assertThat(jdbc.queryForObject("SELECT count(*) FROM working_breaks WHERE business_id = ?", Integer.class, business))
                .isEqualTo(3);
        assertThat(scheduleService.weeklyIntervals(business, 2)).containsExactly(
                new TimeRange(LocalTime.of(10, 0), LocalTime.of(13, 0)),
                new TimeRange(LocalTime.of(14, 15), LocalTime.of(19, 0)));
    }

    @Test
    void fullWeekWithThreeBreaksEachIsAcceptedAndCounted() throws Exception {
        String[] days = new String[7];
        for (int weekday = 1; weekday <= 7; weekday++) {
            days[weekday - 1] = day(weekday, "09:00", "21:00", pause("11:00", "11:15"), pause("14:00", "15:00"),
                    pause("18:00", "18:30"));
        }
        ok(save(week(days)));

        Integer breaks = jdbc.queryForObject("SELECT (properties->>'breaks')::int FROM domain_events "
                + "WHERE business_id = ? AND event_type = 'working_hours.updated'", Integer.class, business);
        Integer workingDays = jdbc.queryForObject("SELECT (properties->>'workingDays')::int FROM domain_events "
                + "WHERE business_id = ? AND event_type = 'working_hours.updated'", Integer.class, business);
        assertThat(workingDays).isEqualTo(7);
        assertThat(breaks).isEqualTo(21);
    }

    @ParameterizedTest
    @ValueSource(strings = {
            "{\"days\":[{\"weekday\":\"mon\",\"isWorking\":false,\"start\":null,\"end\":null,\"breaks\":[]}]}",
            "{\"days\":[{\"weekday\":1,\"isWorking\":\"yes\",\"start\":null,\"end\":null,\"breaks\":[]}]}",
            "{\"days\":[{\"weekday\":1,\"isWorking\":true,\"start\":\"10:00:00\",\"end\":\"19:00\",\"breaks\":[]}]}",
            "{\"days\":[{\"weekday\":1,\"isWorking\":true,\"start\":\"10:00\",\"end\":\"19:00\",\"breaks\":{}}]}",
            "{\"days\":{}}",
            "{\"days\":["})
    void wrongJsonShapeIsAValidationErrorWithoutInternals(String body) throws Exception {
        MvcResult result = save(body);
        String response = result.getResponse().getContentAsString();

        assertThat(result.getResponse().getStatus()).as(response).isEqualTo(400);
        assertThat(ErrorResponseContract.assertConforms(response).path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(response).doesNotContain("Exception", "at app.sheasy", "tools.jackson", "com.fasterxml");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM working_days WHERE business_id = ?", Integer.class, business))
                .isZero();
    }
}
