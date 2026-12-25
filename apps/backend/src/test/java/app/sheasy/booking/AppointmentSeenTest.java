package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.support.TransactionTemplate;

/** BOOK-04a S-AC1…S-AC15 (S-AC8: AppointmentSeenMigrationTest). The clock stands at Monday 2026-11-30 12:00 Baku. */
@ExtendWith(OutputCaptureExtension.class)
class AppointmentSeenTest extends BookingTestBase {

    private static final String DAY = "2026-12-02";

    @Autowired
    StringRedisTemplate redis;

    @Autowired
    TransactionTemplate tx;

    private Master master;
    private String token;

    @BeforeEach
    void signedInMaster() {
        master = master();
        token = token(master);
    }

    @Test
    void sac1sac2_aNewOnlineBookingIsUnseenEverywhereUntilMarked() throws Exception {
        UUID online = online(WEDNESDAY_10);
        UUID manual = row(master, "manual", "scheduled", "2026-12-02T14:00");
        JsonNode before = appointment(online);
        assertThat(before.path("unseen").asBoolean()).isTrue();
        assertThat(before.has("seenAt")).isFalse();
        assertThat(appointment(manual).path("unseen").asBoolean()).isFalse();
        assertThat(flags(list())).containsExactly(true, false);
        String history = "/v1/clients/" + before.path("client").path("id").asText() + "/appointments";
        assertThat(flags(send(get(history)))).containsExactly(true);

        MvcResult result = seen(online);

        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        assertThat(result.getResponse().getContentAsByteArray()).isEmpty();
        JsonNode after = appointment(online);
        assertThat(after.path("unseen").asBoolean()).isFalse();
        assertThat(after.path("updatedAt")).isEqualTo(before.path("updatedAt"));
        assertThat(flags(list())).containsExactly(false, false);
        assertThat(flags(send(get(history)))).containsExactly(false);
    }

    @Test
    void sac1sac2_createEditAndStatusAnswersCarryTheFlag() throws Exception {
        MvcResult manual = send(post("/v1/appointments").contentType(MediaType.APPLICATION_JSON)
                .content(JSON.writeValueAsString(Map.of("client", Map.of("name", "Aysel"), "serviceId", master.service().toString(),
                        "startsAt", baku("2026-12-02T14:00").toString()))));
        assertThat(manual.getResponse().getStatus()).isEqualTo(201);
        assertUnseen(JSON.readTree(manual.getResponse().getContentAsString()), false);

        UUID online = row(master, "online", "scheduled", "2026-11-26T10:00");
        assertUnseen(ok(edit(online, "{\"notes\":\"bir\"}")), true);
        assertUnseen(ok(status(online, "completed")), true);
        assertUnseen(ok(status(online, "scheduled")), true);

        assertMarked(online);

        assertUnseen(ok(edit(online, "{\"notes\":\"iki\"}")), false);
        assertUnseen(ok(status(online, "completed")), false);
    }

    @Test
    void sac3_aRepeatKeepsTheFirstTime() throws Exception {
        UUID online = online(WEDNESDAY_10);
        assertMarked(online);
        Instant first = seenAt(online);

        clock.advance(Duration.ofMinutes(1));
        assertMarked(online);

        assertThat(seenAt(online)).isEqualTo(first);
    }

    @Test
    void sac3_twoParallelRequestsBothSucceedAndWriteOnce() throws Exception {
        jdbc.execute("CREATE TABLE book04_writes (id uuid)");
        jdbc.execute("CREATE FUNCTION book04_count() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN "
                + "INSERT INTO book04_writes VALUES (NEW.id); RETURN NEW; END $$");
        jdbc.execute("CREATE TRIGGER book04_count AFTER UPDATE ON appointments FOR EACH ROW EXECUTE FUNCTION book04_count()");
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            for (int i = 0; i < 10; i++) {
                UUID online = row(master, "online", "scheduled", "2026-12-02T10:00");
                CyclicBarrier barrier = new CyclicBarrier(2);
                List<CompletableFuture<Integer>> calls = new ArrayList<>();
                for (int n = 0; n < 2; n++) {
                    calls.add(CompletableFuture.supplyAsync(() -> {
                        try {
                            barrier.await(10, TimeUnit.SECONDS);
                            return seen(online).getResponse().getStatus();
                        } catch (Exception e) {
                            throw new IllegalStateException(e);
                        }
                    }, pool));
                }
                for (CompletableFuture<Integer> call : calls) {
                    assertThat(call.get(60, TimeUnit.SECONDS)).isEqualTo(204);
                }
                assertThat(count("SELECT count(*) FROM book04_writes WHERE id = ?", online)).isEqualTo(1);
            }
        } finally {
            pool.shutdownNow();
            jdbc.execute("DROP TRIGGER book04_count ON appointments");
            jdbc.execute("DROP FUNCTION book04_count()");
            jdbc.execute("DROP TABLE book04_writes");
        }
    }

    @Test
    void sac4_aManualOneStaysEmptyAndAnyStatusOrTimeOfAnOnlineOneIsMarked() throws Exception {
        UUID manual = row(master, "manual", "scheduled", "2026-12-02T10:00");
        assertMarked(manual);
        assertThat(seenAt(manual)).isNull();

        for (UUID online : List.of(row(master, "online", "cancelled", "2026-12-02T11:00"),
                row(master, "online", "completed", "2026-11-26T10:00"), row(master, "online", "scheduled", "2026-11-26T12:00"))) {
            String before = withoutSeenAt(online);
            assertMarked(online);
            assertThat(seenAt(online)).isNotNull();
            assertThat(withoutSeenAt(online)).isEqualTo(before);
        }
    }

    @Test
    void sac5_noReadMarks() throws Exception {
        UUID online = online(WEDNESDAY_10);
        String client = appointment(online).path("client").path("id").asText();
        list();
        list("unseen", "true");
        send(get("/v1/clients/" + client + "/appointments"));
        // GET on the mark's own URL is not an endpoint.
        error(send(get("/v1/appointments/" + online + "/seen")), 404, "NOT_FOUND");

        assertThat(seenAt(online)).isNull();
    }

    @Test
    void sac6_theFilterKeepsOnlyUnseenOnlineBookingsOfTheRangeByStart() throws Exception {
        UUID later = row(master, "online", "scheduled", "2026-12-02T15:00");
        UUID earlier = row(master, "online", "scheduled", "2026-12-02T11:00");
        assertMarked(row(master, "online", "scheduled", "2026-12-02T12:00"));
        row(master, "manual", "scheduled", "2026-12-02T13:00");
        row(master, "online", "cancelled", "2026-12-02T14:00");
        row(master, "online", "scheduled", "2026-12-03T10:00");

        assertThat(ids(list("status", "scheduled", "unseen", "true"))).containsExactly(earlier.toString(), later.toString());

        String all = list().getResponse().getContentAsString();
        assertThat(list("unseen", "false").getResponse().getContentAsString()).isEqualTo(all);
        assertThat(ids(list())).hasSize(5);
    }

    @Test
    void sac7_editStatusAndClientDeletionKeepItSeen() throws Exception {
        UUID online = row(master, "online", "scheduled", "2026-11-26T10:00");
        assertMarked(online);

        ok(send(patch("/v1/appointments/" + online).contentType(MediaType.APPLICATION_JSON).content("{\"notes\":\"yeni\"}")));
        ok(status(online, "completed"));
        ok(status(online, "scheduled"));
        String client = appointment(online).path("client").path("id").asText();
        assertThat(send(delete("/v1/clients/" + client)).getResponse().getStatus()).isEqualTo(204);

        assertThat(appointment(online).path("unseen").asBoolean()).isFalse();
    }

    @Test
    void sac7_aNewTimeKeepsTheMark() throws Exception {
        UUID online = row(master, "online", "scheduled", "2026-12-02T10:00");
        assertMarked(online);
        Instant first = seenAt(online);

        Instant moved = baku("2026-12-02T16:00");
        JsonNode answer = ok(edit(online, "{\"startsAt\":\"" + moved + "\"}"));

        assertThat(Instant.parse(answer.path("startsAt").asText())).isEqualTo(moved);
        assertUnseen(answer, false);
        assertThat(ids(list("unseen", "true"))).isEmpty();
        assertThat(seenAt(online)).isEqualTo(first);
    }

    @Test
    void sac9sac10_badFilterAndBadIdAreValidationErrors() throws Exception {
        for (String value : List.of("abc", "", "TRUE", "1", "yes")) {
            assertField(list("unseen", value), "unseen");
        }
        assertField(send(post("/v1/appointments/abc/seen")), "appointmentId");
    }

    @Test
    void sac11_anotherMastersAndAnUnknownAppointmentAreTheSameNotFound() throws Exception {
        Master other = master();
        UUID foreign = row(other, "online", "scheduled", "2026-12-02T10:00");
        String before = snapshot(foreign);

        JsonNode refused = error(seen(foreign), 404, "NOT_FOUND");
        JsonNode unknown = error(seen(UUID.randomUUID()), 404, "NOT_FOUND");

        assertThat(refused.path("message")).isEqualTo(unknown.path("message"));
        assertThat(refused.has("details")).isEqualTo(unknown.has("details"));
        assertThat(snapshot(foreign)).isEqualTo(before);
    }

    @Test
    void sac12_noTokenIsUnauthorizedAndTheCommonLimitApplies() throws Exception {
        UUID online = row(master, "online", "scheduled", "2026-12-02T10:00");
        error(mvc.perform(post("/v1/appointments/" + online + "/seen")).andReturn(), 401, "UNAUTHORIZED");

        redis.opsForValue().set("rl:api:" + master.owner(), "300", Duration.ofMinutes(1));
        MvcResult limited = seen(online);

        error(limited, 429, "RATE_LIMITED");
        assertThat(limited.getResponse().getHeader(HttpHeaders.RETRY_AFTER)).isNotNull();
        assertThat(seenAt(online)).isNull();
    }

    @Test
    void sac13_noPersonalDataInLogsAndThePublicAnswerIsUnchanged(CapturedOutput output) throws Exception {
        Map<String, Object> body = body(master, WEDNESDAY_10, "Qzxnamemarker", "+994557779876");
        JsonNode confirmation = created(book(master, body));
        assertThat(confirmation.toString()).doesNotContain("unseen", "seen");
        UUID online = jdbc.queryForObject("SELECT id FROM appointments WHERE business_id = ?", UUID.class, master.business());
        jdbc.update("UPDATE appointments SET notes = 'Qzxnotesmarker' WHERE id = ?", online);

        assertMarked(online);
        error(seen(UUID.randomUUID()), 404, "NOT_FOUND");

        assertThat(output.getAll()).contains("/v1/appointments/" + online + "/seen")
                .doesNotContain("Qzxnamemarker", "Qzxnotesmarker", "557779876");
    }

    /** The conforms check also refuses any field the contract does not declare. */
    @Test
    void sac13_publicReadsDoNotTellAboutTheMark() throws Exception {
        UUID online = online(WEDNESDAY_10);
        String profile = "/v1/public/masters/" + master.slug();
        String slots = profile + "/slots?serviceId=" + master.service() + "&from=" + DAY + "&to=" + DAY;
        String profileBefore = publicRead(profile, "PublicMaster");
        String slotsBefore = publicRead(slots, "PublicSlotsResponse");

        assertMarked(online);

        assertThat(publicRead(profile, "PublicMaster")).isEqualTo(profileBefore);
        assertThat(publicRead(slots, "PublicSlotsResponse")).isEqualTo(slotsBefore);
    }

    /** The SQL of «Как поймём, что функция работает», verbatim; rolled back because it reads the whole table. */
    @Test
    void sac15_theMetricQueryGivesFiftyPercent() {
        String metric = """
                SELECT date_trunc('week', created_at AT TIME ZONE 'Asia/Baku') AS week,
                       count(*) AS online_bookings,
                       round(100.0 * count(*) FILTER (WHERE seen_at <= created_at + interval '1 hour') / count(*), 1) AS seen_within_hour_pct
                FROM appointments
                WHERE source = 'online'
                  AND created_at >= :released_at                 -- выпуск приложения с BOOK-04, не раньше миграции
                  AND created_at <= now() - interval '1 hour'
                GROUP BY 1 ORDER BY 1;
                """.replace(":released_at", "?");
        Instant created = Instant.now().minus(Duration.ofDays(2));
        Instant released = created.minus(Duration.ofDays(1));

        List<Map<String, Object>> rows = tx.execute(transaction -> {
            transaction.setRollbackOnly();
            jdbc.update("DELETE FROM appointments");
            for (Integer minutes : new Integer[] {10, 60, 61, null}) {
                metricRow(created, minutes);
            }
            metricRow(Instant.now().minus(Duration.ofMinutes(30)), 1);
            metricRow(released.minus(Duration.ofDays(1)), 1);
            return jdbc.queryForList(metric, Timestamp.from(released));
        });

        assertThat(rows).singleElement().satisfies(row -> {
            assertThat(row.get("online_bookings")).isEqualTo(4L);
            assertThat(row.get("seen_within_hour_pct").toString()).isEqualTo("50.0");
        });
    }

    // ───────────── helpers ─────────────

    private void metricRow(Instant createdAt, Integer seenAfterMinutes) {
        jdbc.update("INSERT INTO appointments (id, business_id, service_name, duration_minutes, starts_at, ends_at, source, "
                        + "created_at, seen_at) VALUES (gen_random_uuid(), ?, 'X', 30, now(), now() + interval '30 minutes', 'online', ?, ?)",
                master.business(), Timestamp.from(createdAt),
                seenAfterMinutes == null ? null : Timestamp.from(createdAt.plus(Duration.ofMinutes(seenAfterMinutes))));
    }

    private UUID online(String localStart) throws Exception {
        created(book(master, body(master, localStart)));
        return jdbc.queryForObject("SELECT id FROM appointments WHERE business_id = ? AND source = 'online'", UUID.class,
                master.business());
    }

    private UUID row(Master m, String source, String status, String localStart) {
        UUID client = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name) VALUES (?, ?, 'Aysel')", client, m.business());
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, starts_at, ends_at, "
                        + "status, source) VALUES (?, ?, ?, 'Manikür', 30, ?, ?, ?, ?)", id, m.business(), client,
                Timestamp.from(baku(localStart)), Timestamp.from(baku(localStart).plus(Duration.ofMinutes(30))), status, source);
        return id;
    }

    private MvcResult send(MockHttpServletRequestBuilder request) throws Exception {
        return mvc.perform(request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
    }

    private MvcResult seen(UUID id) throws Exception {
        return send(post("/v1/appointments/" + id + "/seen"));
    }

    private void assertMarked(UUID id) throws Exception {
        assertThat(seen(id).getResponse().getStatus()).isEqualTo(204);
    }

    private MvcResult edit(UUID id, String json) throws Exception {
        return send(patch("/v1/appointments/" + id).contentType(MediaType.APPLICATION_JSON).content(json));
    }

    private static void assertUnseen(JsonNode appointment, boolean expected) {
        SpecSchemaContract.assertConforms("Appointment", appointment.toString());
        assertThat(appointment.path("unseen").asBoolean()).isEqualTo(expected);
    }

    private String publicRead(String url, String schema) throws Exception {
        String content = ok(mvc.perform(get(url)).andReturn()).toString();
        SpecSchemaContract.assertConforms(schema, content);
        assertThat(content).doesNotContain("unseen", "seen_at", "seenAt");
        return content;
    }

    private MvcResult status(UUID id, String status) throws Exception {
        return send(post("/v1/appointments/" + id + "/status").contentType(MediaType.APPLICATION_JSON)
                .content("{\"status\":\"" + status + "\"}"));
    }

    private MvcResult list(String... params) throws Exception {
        MockHttpServletRequestBuilder request = get("/v1/appointments").param("from", DAY).param("to", DAY);
        for (int i = 0; i < params.length; i += 2) {
            request.param(params[i], params[i + 1]);
        }
        return send(request);
    }

    private static JsonNode ok(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isEqualTo(200);
        return JSON.readTree(content);
    }

    private JsonNode appointment(UUID id) throws Exception {
        return SpecSchemaContract.assertConforms("Appointment", ok(send(get("/v1/appointments/" + id))).toString());
    }

    private static List<Boolean> flags(MvcResult result) throws Exception {
        List<Boolean> flags = new ArrayList<>();
        for (JsonNode item : ok(result).path("items")) {
            assertThat(item.path("unseen").isBoolean()).isTrue();
            flags.add(item.path("unseen").asBoolean());
        }
        return flags;
    }

    private static List<String> ids(MvcResult result) throws Exception {
        List<String> ids = new ArrayList<>();
        ok(result).path("items").forEach(item -> ids.add(item.path("id").asText()));
        return ids;
    }

    private static void assertField(MvcResult result, String field) throws Exception {
        JsonNode fields = error(result, 400, "VALIDATION_ERROR").path("details").path("fields");
        assertThat(fields).hasSize(1);
        assertThat(fields.get(0).path("field").asText()).isEqualTo(field);
        assertThat(fields.get(0).path("code").asText()).isEqualTo("format");
    }

    private Instant seenAt(UUID id) {
        Timestamp value = jdbc.queryForObject("SELECT seen_at FROM appointments WHERE id = ?", Timestamp.class, id);
        return value == null ? null : value.toInstant();
    }

    /** S4: every other column of the row. */
    private String withoutSeenAt(UUID id) {
        return jdbc.queryForObject("SELECT (to_jsonb(a) - 'seen_at')::text FROM appointments a WHERE id = ?", String.class, id);
    }

    private String snapshot(UUID id) {
        return jdbc.queryForObject("SELECT a::text FROM appointments a WHERE id = ?", String.class, id);
    }
}
