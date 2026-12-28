package app.sheasy.devices;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.config.TimeConfig;
import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import app.sheasy.support.TestClock;
import io.micrometer.core.instrument.MeterRegistry;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.ZonedDateTime;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.TimeZone;
import java.util.UUID;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.context.annotation.AnnotationConfigApplicationContext;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;
import org.springframework.test.web.servlet.MvcResult;

/** QA, TECH-148: the 35-day boundary through the real entry points, the schedule at work, and the neighbouring rules. */
@ExtendWith(OutputCaptureExtension.class)
class DeviceRetentionQaTest extends IntegrationTest {

    @Autowired
    DeviceRetention retention;

    @Autowired
    DeviceRepository repository;

    @Autowired
    DeviceService devices;

    @Autowired
    ObjectProvider<MeterRegistry> metrics;

    @Autowired
    JwtService jwtService;

    /** Rules 1 and 2 share one boundary: whoever is not pushed is deleted, whoever is pushed stays. */
    @ParameterizedTest(name = "silent for {0} → live = {1}")
    @CsvSource({"PT839H, true", "PT840H, true", "PT840H0.000001S, false", "PT840H1M, false"}) // 840 h = 35 days
    void pushAndCleanupAgreeOnTheBoundary(Duration silent, boolean live) {
        UUID user = createUser();
        UUID business = createBusiness(user);
        Instant now = Instant.now().truncatedTo(ChronoUnit.MICROS);
        Clock fixed = Clock.fixed(now, ZoneOffset.UTC);
        UUID device = device(user, now.minus(silent));

        assertThat(new DeviceService(repository, fixed, metrics).pushTargets(business)).hasSize(live ? 1 : 0);
        assertThat(ids(user)).as("reading the recipients deletes nothing").containsExactly(device);

        new DeviceRetention(repository, fixed).deleteStale();
        assertThat(ids(user)).hasSize(live ? 1 : 0);
    }

    /**
     * The annotation in a real scheduler whose clock starts just before 04:10 Baku, with a JVM in another time zone. The
     * first run fails (no database); the next one comes 24 h later and catches up.
     */
    @Test
    void runsAt0410BakuInAnyServerZoneAndAFailedRunIsCaughtUpTheNextDay(CapturedOutput output) throws Exception {
        UUID user = createUser();
        ZonedDateTime firstRun = ZonedDateTime.now(TimeConfig.BUSINESS_ZONE).toLocalDate().plusDays(1).atTime(4, 10)
                .atZone(TimeConfig.BUSINESS_ZONE);
        Instant secondRun = firstRun.plusDays(1).toInstant();
        UUID stale = device(user, secondRun.minus(Duration.ofDays(36)));
        UUID young = device(user, secondRun.minus(Duration.ofDays(34)));
        TestClock schedulerClock = new TestClock();
        schedulerClock.startAt(firstRun.toInstant().minusMillis(700));
        List<Instant> runs = new CopyOnWriteArrayList<>();
        JdbcTemplate noDatabase = new JdbcTemplate(new DriverManagerDataSource("jdbc:postgresql://127.0.0.1:1/none"));
        DeviceRepository failsOnce = new DeviceRepository(jdbc) {
            @Override
            int deleteSeenBefore(Instant cutoff) {
                runs.add(schedulerClock.instant());
                if (runs.size() > 1) {
                    return super.deleteSeenBefore(cutoff);
                }
                schedulerClock.startAt(secondRun.minusMillis(700)); // almost a day passes
                return new DeviceRepository(noDatabase).deleteSeenBefore(cutoff);
            }
        };

        TimeZone serverZone = TimeZone.getDefault();
        TimeZone.setDefault(TimeZone.getTimeZone("America/New_York"));
        try (AnnotationConfigApplicationContext context = new AnnotationConfigApplicationContext()) {
            context.registerBean(DeviceRetention.class, () -> new DeviceRetention(failsOnce, schedulerClock));
            context.registerBean(ThreadPoolTaskScheduler.class, () -> {
                ThreadPoolTaskScheduler scheduler = new ThreadPoolTaskScheduler();
                scheduler.setClock(schedulerClock);
                return scheduler;
            });
            context.register(Scheduling.class);
            context.refresh();
            long deadline = System.nanoTime() + Duration.ofSeconds(10).toNanos();
            while (ids(user).size() > 1 && System.nanoTime() < deadline) {
                Thread.sleep(20);
            }
        } finally {
            TimeZone.setDefault(serverZone);
        }

        assertThat(ids(user)).containsExactly(young);
        assertThat(runs).hasSize(2);
        assertThat(runs.get(0)).isBetween(firstRun.toInstant(), firstRun.toInstant().plusSeconds(5));
        assertThat(runs.get(1)).isBetween(secondRun, secondRun.plusSeconds(5));
        assertThat(output.getAll()).contains("Unexpected error occurred in scheduled task").containsOnlyOnce("stale_devices_deleted")
                .doesNotContain("Qzxqa").doesNotContain(user.toString()).doesNotContain(stale.toString());
    }

    /** The phone came back before the cleanup: same row and {@code id}, pushes again, and the job leaves it alone. */
    @Test
    void silentPhoneThatReturnsBeforeTheCleanupKeepsItsId() throws Exception {
        UUID user = createUser();
        UUID business = createBusiness(user);
        String token = "Qzxqa-" + UUID.randomUUID();
        UUID id = register(user, token);
        silence(id);
        assertThat(devices.pushTargets(business)).isEmpty();

        assertThat(register(user, token)).isEqualTo(id);
        retention.deleteStale();

        assertThat(devices.pushTargets(business)).extracting(PushTarget::id).containsExactly(id);
    }

    /** Silent rows still count towards the ten and are the first to go. */
    @Test
    void eleventhDeviceReplacesTheSilentOneNotALiveOne() throws Exception {
        UUID user = createUser();
        UUID silent = register(user, "Qzxqa-" + UUID.randomUUID());
        silence(silent);
        for (int i = 0; i < 9; i++) {
            register(user, "Qzxqa-" + UUID.randomUUID());
        }
        List<UUID> before = ids(user);
        assertThat(before).hasSize(10).contains(silent);

        UUID eleventh = register(user, "Qzxqa-" + UUID.randomUUID());

        assertThat(ids(user)).hasSize(10).contains(eleventh).doesNotContain(silent)
                .containsAll(before.stream().filter(id -> !id.equals(silent)).toList());
    }

    @Test
    void logoutAndLogoutAllStillDeleteSilentRows() throws Exception {
        UUID user = createUser();
        UUID first = register(user, "Qzxqa-" + UUID.randomUUID());
        UUID second = register(user, "Qzxqa-" + UUID.randomUUID());
        UUID live = register(user, "Qzxqa-" + UUID.randomUUID());
        silence(first);
        silence(second);

        assertThat(postAs(user, "/v1/auth/logout", "{\"refreshToken\":\"unknown\",\"deviceId\":\"" + first + "\"}")
                .getResponse().getStatus()).isEqualTo(204);
        assertThat(ids(user)).containsExactlyInAnyOrder(second, live);

        assertThat(postAs(user, "/v1/auth/logout-all", "").getResponse().getStatus()).isEqualTo(204);
        assertThat(ids(user)).isEmpty();
    }

    @EnableScheduling
    static class Scheduling {
    }

    private UUID register(UUID user, String token) throws Exception {
        MvcResult result = postAs(user, "/v1/devices", "{\"fcmToken\":\"" + token + "\",\"platform\":\"ios\"}");
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return jdbc.queryForObject("SELECT id FROM devices WHERE fcm_token = ?", UUID.class, token);
    }

    private MvcResult postAs(UUID user, String url, String body) throws Exception {
        return mvc.perform(post(url).header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(user))
                .contentType(MediaType.APPLICATION_JSON).content(body)).andReturn();
    }

    private void silence(UUID device) {
        jdbc.update("UPDATE devices SET last_seen_at = ? WHERE id = ?",
                Timestamp.from(clock.instant().minus(Duration.ofDays(36))), device);
    }

    private UUID device(UUID user, Instant lastSeen) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO devices (id, user_id, fcm_token, platform, last_seen_at) VALUES (?, ?, ?, 'ios', ?)",
                id, user, "Qzxqa-" + id, Timestamp.from(lastSeen));
        return id;
    }

    private List<UUID> ids(UUID user) {
        return jdbc.queryForList("SELECT id FROM devices WHERE user_id = ?", UUID.class, user);
    }
}
