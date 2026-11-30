package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;

/** PROFILE-01 AC Security: {@code displayName} and {@code contactPhone} are not logged unmasked (log-capture test). */
@ExtendWith(OutputCaptureExtension.class)
class ProfileLoggingTest extends IntegrationTest {

    private static final String NAME_MARKER = "Marqzxwv";
    private static final String PHONE = "+994557771234";

    @Autowired
    JwtService jwtService;

    @Test
    void nameAndPhoneAreNotLoggedOnSuccessAndOnValidationErrors(CapturedOutput output) throws Exception {
        UUID user = createUser();
        createBusiness(user);
        String bearer = "Bearer " + jwtService.issueAccessToken(user);

        mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"displayName\":\"" + NAME_MARKER + " Tqzxwvb\",\"contactPhone\":\"" + PHONE + "\"}"))
                .andExpect(status().isOk());
        mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, bearer)).andExpect(status().isOk());
        // Rejected values must not be echoed into the log either.
        mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"displayName\":\"" + NAME_MARKER + " 7\",\"contactPhone\":\"+99455777123\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, bearer).contentType(MediaType.APPLICATION_JSON)
                .content("{\"sectors\":[\"" + NAME_MARKER + "\"],\"displayName\":\"" + NAME_MARKER + "\"}"))
                .andExpect(status().isBadRequest());

        assertThat(output.getOut()).contains("\"path\":\"/v1/me/profile\"")
                .doesNotContain(NAME_MARKER).doesNotContain(PHONE).doesNotContain("557771234");
    }
}
