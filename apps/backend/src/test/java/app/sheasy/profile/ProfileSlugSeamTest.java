package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;

import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/** PROFILE-01 rule 7: the PROFILE-02 slug seam is called in the same transaction, only when a name is set. */
class ProfileSlugSeamTest extends IntegrationTest {

    static class Recorder implements SlugAutoRegeneration {

        final List<String> calls = new CopyOnWriteArrayList<>();
        volatile boolean inTransaction;
        volatile boolean fail;

        @Override
        public void regenerateFromName(UUID businessId, String displayName) {
            calls.add(businessId + "|" + displayName);
            inTransaction = TransactionSynchronizationManager.isActualTransactionActive();
            if (fail) {
                throw new IllegalStateException("slug service failed");
            }
        }
    }

    @TestConfiguration
    static class Config {

        @Bean
        @Primary
        Recorder recorder() {
            return new Recorder();
        }
    }

    @Autowired
    JwtService jwtService;

    @Autowired
    Recorder recorder;

    UUID business;
    String token;

    @BeforeEach
    void master() {
        UUID user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
        recorder.calls.clear();
        recorder.fail = false;
        recorder.inTransaction = false;
    }

    private MvcResult patchProfile(String body) throws Exception {
        return mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    @Test
    void settingTheNameCallsTheSlugServiceInTheSameTransaction() throws Exception {
        assertThat(patchProfile("{\"displayName\":\"  Aynur   Məmmədova \"}").getResponse().getStatus()).isEqualTo(200);
        assertThat(recorder.calls).containsExactly(business + "|Aynur Məmmədova");
        assertThat(recorder.inTransaction).isTrue();
    }

    @Test
    void otherFieldsAndClearingTheNameDoNotCallTheSlugService() throws Exception {
        patchProfile("{\"bufferMinutes\":5,\"contactPhone\":\"+994501234567\"}");
        patchProfile("{\"displayName\":null}");
        patchProfile("{\"displayName\":\"\"}");
        patchProfile("{\"displayName\":\"A\"}");
        assertThat(recorder.calls).isEmpty();
    }

    @Test
    void failureOfTheSlugServiceRollsTheProfileUpdateBack() throws Exception {
        recorder.fail = true;
        assertThat(patchProfile("{\"displayName\":\"Aynur\",\"onboardingCompleted\":true}").getResponse().getStatus())
                .isEqualTo(500);
        assertThat(jdbc.queryForObject("SELECT display_name FROM businesses WHERE id = ?", String.class, business)).isNull();
        assertThat(jdbc.queryForObject("SELECT onboarding_completed_at IS NULL FROM businesses WHERE id = ?", Boolean.class, business)).isTrue();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'onboarding.completed'",
                Integer.class, business)).isZero();
    }
}
