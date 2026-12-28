package app.sheasy.devices;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.test.web.servlet.MvcResult;
import tools.jackson.databind.json.JsonMapper;

/** TECH-148: registrations that went silent (UI-29, server rules 1–4). */
@ExtendWith(OutputCaptureExtension.class)
class DeviceRetentionTest extends IntegrationTest {

    @Autowired
    DeviceRetention retention;

    @Autowired
    DeviceRepository repository;

    @Autowired
    DeviceService devices;

    @Autowired
    JwtService jwtService;

    /** T-AC2. */
    @Test
    void jobDeletesOnlyRowsOlderThan35DaysAndLogsACountOnly(CapturedOutput output) {
        UUID user = createUser();
        Instant now = clock.instant();
        UUID old = device(user, now.minus(Duration.ofDays(35)).minusSeconds(60));
        UUID young = device(user, now.minus(Duration.ofDays(34).plusHours(23)));

        assertThat(retention.deleteStale()).isPositive();

        assertThat(jdbc.queryForList("SELECT id FROM devices WHERE user_id = ?", UUID.class, user))
                .containsExactly(young);
        assertThat(output.getAll()).containsPattern("stale_devices_deleted rows=\\d+").doesNotContain("Qzxstale")
                .doesNotContain(user.toString()).doesNotContain(old.toString());
    }

    /** Exactly at the cutoff the device still gets pushes and is not deleted; one microsecond older is both. */
    @Test
    void cutoffItselfIsKeptAndPushed() {
        UUID user = createUser();
        UUID business = createBusiness(user);
        Instant cutoff = clock.instant().minus(DeviceRetention.KEEP).truncatedTo(ChronoUnit.MICROS);
        UUID device = device(user, cutoff);

        assertThat(repository.pushTargets(business, cutoff)).extracting(PushTarget::id).containsExactly(device);
        repository.deleteSeenBefore(cutoff);
        assertThat(count(device)).isEqualTo(1);

        Instant justAfter = cutoff.plus(1, ChronoUnit.MICROS);
        assertThat(repository.pushTargets(business, justAfter)).isEmpty();
        repository.deleteSeenBefore(justAfter);
        assertThat(count(device)).isZero();
    }

    /** T-AC3. */
    @Test
    void deletedPhoneRegistersAgainWithANewIdAndLogoutWithTheOldIdSucceeds() throws Exception {
        UUID user = createUser();
        UUID business = createBusiness(user);
        String bearer = "Bearer " + jwtService.issueAccessToken(user);
        String body = "{\"fcmToken\":\"Qzxstale-" + UUID.randomUUID() + "\",\"platform\":\"ios\"}";
        UUID old = register(bearer, body);
        jdbc.update("UPDATE devices SET last_seen_at = ? WHERE id = ?",
                Timestamp.from(clock.instant().minus(Duration.ofDays(36))), old);
        retention.deleteStale();
        assertThat(count(old)).isZero();

        UUID again = register(bearer, body);

        assertThat(again).isNotEqualTo(old);
        assertThat(devices.pushTargets(business)).extracting(PushTarget::id).containsExactly(again);
        MvcResult logout = mvc.perform(post("/v1/auth/logout").header(HttpHeaders.AUTHORIZATION, bearer)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"unknown\",\"deviceId\":\"" + old + "\"}")).andReturn();
        assertThat(logout.getResponse().getStatus()).isEqualTo(204);
        assertThat(count(again)).isEqualTo(1);
    }

    @Test
    void runsDailyAtNightInBaku() throws Exception {
        Scheduled scheduled = DeviceRetention.class.getDeclaredMethod("deleteStale").getAnnotation(Scheduled.class);
        assertThat(scheduled.cron()).isEqualTo("0 10 4 * * *");
        assertThat(scheduled.zone()).isEqualTo("Asia/Baku");
    }

    private UUID register(String bearer, String body) throws Exception {
        MvcResult result = mvc.perform(post("/v1/devices").header(HttpHeaders.AUTHORIZATION, bearer)
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return UUID.fromString(JsonMapper.builder().build().readTree(result.getResponse().getContentAsString())
                .path("id").asString());
    }

    private UUID device(UUID user, Instant lastSeen) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform, last_seen_at) VALUES (?, ?, ?, 'ios', ?)",
                id, user, "Qzxstale-" + id, Timestamp.from(lastSeen));
        return id;
    }

    private int count(UUID device) {
        return jdbc.queryForObject("SELECT count(*) FROM devices WHERE id = ?", Integer.class, device);
    }
}
