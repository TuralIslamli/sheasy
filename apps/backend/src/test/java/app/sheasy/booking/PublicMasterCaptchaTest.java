package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import app.sheasy.support.IntegrationTest;
import app.sheasy.support.SpecSchemaContract;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MvcResult;

/** BOOKING-01 rule 3: {@code captchaRequired} = {@code BOOKING_CAPTCHA_ENABLED} (default false: PublicMastersApiTest). */
@TestPropertySource(properties = "sheasy.booking.captcha-enabled=true")
class PublicMasterCaptchaTest extends IntegrationTest {

    @Test
    void captchaRequiredFollowsTheFlag() throws Exception {
        UUID business = createBusiness(createUser());
        String slug = jdbc.queryForObject("SELECT slug FROM businesses WHERE id = ?", String.class, business);

        MvcResult result = mvc.perform(get("/v1/public/masters/" + slug).with(r -> {
            r.setRemoteAddr("10.250.0." + (1 + (int) (Math.random() * 250)));
            return r;
        })).andReturn();

        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(SpecSchemaContract.assertConforms("PublicMaster", result.getResponse().getContentAsString())
                .path("captchaRequired").asBoolean()).isTrue();
    }
}
