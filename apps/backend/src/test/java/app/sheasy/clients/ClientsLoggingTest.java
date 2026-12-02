package app.sheasy.clients;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;

/**
 * CLIENT-01 AC Security (SECURITY.md, D-48): client names, phones, notes and the search query are not logged, also not by
 * the access log, on success and on every error path.
 */
@ExtendWith(OutputCaptureExtension.class)
class ClientsLoggingTest extends ClientsTestBase {

    private static final String NAME_MARKER = "Qzxnamemarker";
    private static final String NOTES_MARKER = "Qzxnotesmarker";
    private static final String RENAMED_MARKER = "Qzxrenamedmarker";
    private static final String PHONE = "+994557771234";
    private static final String OTHER_PHONE = "+994709990000";

    @Test
    void namesPhonesNotesAndTheSearchQueryAreNotLogged(CapturedOutput output) throws Exception {
        UUID id = client(business, "Aysel " + NAME_MARKER, PHONE, Instant.now());
        client(business, "Other " + NAME_MARKER, OTHER_PHONE, Instant.now());
        jdbc.update("UPDATE clients SET notes = ? WHERE id = ?", NOTES_MARKER, id);
        appointment(business, id, "completed", Instant.now().minus(Duration.ofDays(1)), "10");
        String bearer = "Bearer " + token;

        mvc.perform(get("/v1/clients").param("query", "Aysel").header(HttpHeaders.AUTHORIZATION, bearer)).andReturn();
        mvc.perform(get("/v1/clients").param("query", "557771").header(HttpHeaders.AUTHORIZATION, bearer)).andReturn();
        mvc.perform(get("/v1/clients").param("query", "").header(HttpHeaders.AUTHORIZATION, bearer)).andReturn();
        mvc.perform(get("/v1/clients/" + id).header(HttpHeaders.AUTHORIZATION, bearer)).andReturn();
        mvc.perform(get("/v1/clients/" + id + "/appointments").header(HttpHeaders.AUTHORIZATION, bearer)).andReturn();
        mvc.perform(patch("/v1/clients/" + id).header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"name\":\"" + RENAMED_MARKER + "\",\"notes\":\"" + NOTES_MARKER + " changed\"}")).andReturn();
        // Rejected values, a phone conflict and a foreign client must not echo their values either.
        mvc.perform(patch("/v1/clients/" + id).header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"name\":\"" + RENAMED_MARKER + " 7\",\"phoneNumber\":\"+99455777123\",\"notes\":\""
                        + NOTES_MARKER + "x".repeat(1001) + "\"}")).andReturn();
        mvc.perform(patch("/v1/clients/" + id).header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"phoneNumber\":\"" + OTHER_PHONE + "\"}")).andReturn();
        mvc.perform(patch("/v1/clients/" + UUID.randomUUID()).header(HttpHeaders.AUTHORIZATION, bearer)
                .contentType(MediaType.APPLICATION_JSON).content("{\"name\":\"" + RENAMED_MARKER + "\"}")).andReturn();
        mvc.perform(patch("/v1/clients/" + id).header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"notes\":[\"" + NOTES_MARKER + "\"]")).andReturn();

        assertThat(output.getOut()).contains("\"path\":\"/v1/clients\"").contains("\"path\":\"/v1/clients/" + id + "\"")
                .doesNotContain("Aysel").doesNotContain("557771")
                .doesNotContain(NAME_MARKER).doesNotContain(NOTES_MARKER).doesNotContain(RENAMED_MARKER)
                .doesNotContain(PHONE).doesNotContain("557771234").doesNotContain(OTHER_PHONE).doesNotContain("709990000");
        assertThat(output.getErr()).doesNotContain(NAME_MARKER).doesNotContain(NOTES_MARKER).doesNotContain(PHONE);
    }
}
