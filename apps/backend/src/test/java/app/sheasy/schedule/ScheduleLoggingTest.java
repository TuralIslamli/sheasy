package app.sheasy.schedule;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;

/** PROFILE-05 AC Security: day-off labels and the client data of conflicts are not logged, on success and on error paths. */
@ExtendWith(OutputCaptureExtension.class)
class ScheduleLoggingTest extends ScheduleTestBase {

    private static final String LABEL_MARKER = "Qzxlabelmarker";
    private static final String NAME_MARKER = "Qzxnamemarker";
    private static final String PHONE = "+994557771234";

    @Test
    void labelsAndClientDataAreNotLoggedOnAnyPath(CapturedOutput output) throws Exception {
        String id = dayOff(create(range(today().plusDays(10), today().plusDays(12), LABEL_MARKER)), 201).path("id").asText();
        create(range(today().plusDays(12), today().plusDays(14), LABEL_MARKER)); // 409 overlap
        create(range(today().minusDays(1), today(), LABEL_MARKER)); // 400 start_in_past
        create(range(today(), today(), LABEL_MARKER + "x".repeat(60))); // 400 too long
        create("{\"startDate\":[\"" + LABEL_MARKER + "\"],\"endDate\":\"" + LABEL_MARKER + "\"}"); // 400 wrong type
        create("{\"label\":\"" + LABEL_MARKER + "\""); // 400 malformed
        edit(id, "{\"label\":\"" + LABEL_MARKER + " changed\"}");
        edit(UUID.randomUUID(), "{\"label\":\"" + LABEL_MARKER + "\"}"); // 404
        edit(otherToken, id, "{\"label\":\"" + LABEL_MARKER + "\"}"); // 404, other master
        listDaysOff(token);
        UUID client = client(business, "Aysel " + NAME_MARKER, PHONE);
        appointment(business, client, "scheduled", baku(today().plusDays(11) + "T11:00:00"), 60);
        conflicts(token);
        conflicts(token, "from", NAME_MARKER);

        assertThat(output.getOut()).contains("\"path\":\"/v1/me/days-off\"").contains("\"path\":\"/v1/me/schedule-conflicts\"")
                .doesNotContain(LABEL_MARKER).doesNotContain(NAME_MARKER).doesNotContain(PHONE).doesNotContain("557771234");
        assertThat(output.getErr()).doesNotContain(LABEL_MARKER).doesNotContain(NAME_MARKER).doesNotContain("557771234");
    }
}
