package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.request;

import app.sheasy.support.SpecSchemaContract;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.math.BigDecimal;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.transaction.support.TransactionTemplate;

/** CLIENT-02 S1–S19: {@code DELETE /v1/clients/{clientId}}. The clock stands at Monday 2026-11-30 12:00 Baku. */
@ExtendWith(OutputCaptureExtension.class)
class ClientDeletionTest extends BookingTestBase {

    private static final String PHONE = "+994501112233";
    private static final String PAST = "2026-11-26T10:00";
    private static final int ROUNDS = 15;

    @Autowired
    TransactionTemplate tx;

    private Master master;
    private String token;

    @BeforeEach
    void signedInMaster() {
        master = master();
        token = token(master);
    }

    // ───────────── core logic ─────────────

    @Test
    void s1s2_theAppointmentsAndTheIncomeStayWithoutTheClient() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        List<UUID> ids = List.of(row(master, client, "completed", "2026-11-23T10:00", "30.00"), row(master, client, "completed", "2026-11-24T10:00", "45.00"),
                row(master, client, "no_show", "2026-11-25T10:00", "20.00"), row(master, client, "cancelled", PAST, "20.00"));
        List<JsonNode> before = new ArrayList<>();
        for (UUID id : ids) {
            before.add(appointment(fetch(id)));
        }
        assertThat(income()).isEqualByComparingTo("75.00");

        MvcResult result = delete(client);

        assertThat(result.getResponse().getStatus()).isEqualTo(204);
        assertThat(result.getResponse().getContentAsByteArray()).isEmpty();
        assertThat(count("SELECT count(*) FROM clients WHERE id = ?", client)).isZero();
        for (int i = 0; i < ids.size(); i++) {
            ObjectNode expected = (ObjectNode) before.get(i);
            expected.putNull("client").putNull("bookedName").putNull("notes");
            JsonNode after = appointment(fetch(ids.get(i)));
            assertThat(Instant.parse(after.path("updatedAt").asText())).isBetween(baku("2026-11-30T12:00"), clock.instant());
            expected.set("updatedAt", after.path("updatedAt"));
            assertThat(after).isEqualTo(expected);
        }
        assertThat(income()).isEqualByComparingTo("75.00");
    }

    @Test
    void s3_aClientWithoutAppointmentsAndWithoutAPhoneIsDeleted() throws Exception {
        UUID other = client(master, "Nigar", PHONE);
        UUID kept = row(master, other, "completed", PAST, "20.00");
        UUID client = client(master, "Aysel", null);

        assertDeleted(client);

        assertThat(count("SELECT count(*) FROM clients WHERE id = ?", client)).isZero();
        assertThat(appointment(fetch(kept)).path("client").path("id").asText()).isEqualTo(other.toString());
    }

    @Test
    void s4_aPastScheduledAppointmentDoesNotBlockAndCanBeCompletedLater() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        UUID id = row(master, client, "scheduled", PAST, "20.00");

        assertDeleted(client);

        JsonNode completed = appointment(status(id, "completed"));
        assertThat(completed.path("status").asText()).isEqualTo("completed");
        assertThat(completed.path("client").isNull()).isTrue();
        assertThat(income()).isEqualByComparingTo("20.00");
    }

    @Test
    void s5_aCancelledFutureAppointmentDoesNotBlock() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        row(master, client, "cancelled", "2026-12-01T10:00", "20.00");

        assertDeleted(client);
    }

    @Test
    void s6_theOnlineNameAndThePhoneHashAreErasedConsentAndSpamHashesStay() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        UUID id = onlinePast(PHONE, "Aysel Məmmədova");
        assertThat(appointment(fetch(id)).path("bookedName").asText()).isEqualTo("Aysel Məmmədova");
        Map<String, Object> before = online(id);
        assertThat(before.get("client_phone_hash")).isEqualTo(hasher.hash(PHONE));
        assertThat(before).doesNotContainValue(null);

        assertDeleted(client);

        Map<String, Object> after = online(id);
        assertThat(after.get("client_phone_hash")).isNull();
        before.remove("client_phone_hash");
        assertThat(after).containsAllEntriesOf(before);
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND booked_name IS NULL AND client_id IS NULL", id)).isEqualTo(1);
    }

    @Test
    void s7_anOnlineBookingMovedToAnotherClientLosesTheOnlineNameAndTheHashOnly() throws Exception {
        UUID x = client(master, "Aysel", PHONE);
        UUID y = client(master, "Nigar", phone());
        UUID moved = onlinePast(PHONE, "Aysel Məmmədova");
        appointment(edit(moved, "{\"clientId\":\"" + y + "\",\"notes\":\"qeyd\"}"));
        UUID unrelated = onlinePast(phone(), "Kamran");
        Master other = master();
        client(other, "Aysel", PHONE);
        UUID foreign = onlinePast(other, PHONE, "Aysel Məmmədova");

        assertDeleted(x);

        JsonNode kept = appointment(fetch(moved));
        assertThat(kept.path("client").path("id").asText()).isEqualTo(y.toString());
        assertThat(kept.path("notes").asText()).isEqualTo("qeyd");
        assertThat(kept.path("bookedName").isNull()).isTrue();
        assertThat(online(moved).get("client_phone_hash")).isNull();
        assertThat(online(unrelated).get("client_phone_hash")).isNotNull();
        assertThat(online(foreign).get("client_phone_hash")).isEqualTo(hasher.hash(PHONE));
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND booked_name = 'Aysel Məmmədova' AND client_id IS NOT NULL",
                foreign)).isEqualTo(1);
    }

    @Test
    void s8_theSamePhoneCreatesANewClientInTheAppAndOnline() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        row(master, client, "completed", PAST, "20.00");
        assertDeleted(client);

        JsonNode created = appointment(create("{\"name\":\"Aysel Yeni\",\"phoneNumber\":\"" + PHONE + "\"}", "client", "2026-12-01T10:00"));

        UUID second = UUID.fromString(created.path("client").path("id").asText());
        assertThat(second).isNotEqualTo(client);
        assertThat(created.path("client").path("name").asText()).isEqualTo("Aysel Yeni");
        assertThat(card(second).path("visitsCount").asInt()).isZero();

        appointment(status(UUID.fromString(created.path("id").asText()), "cancelled"));
        assertDeleted(second);
        String booking = created(book(master, body(master, WEDNESDAY_10, "Aysel Onlayn", PHONE))).path("bookingId").asText();
        JsonNode online = appointment(fetch(UUID.fromString(booking)));
        assertThat(online.path("client").path("id").asText()).isNotIn(client.toString(), second.toString());
        assertThat(online.path("client").path("name").asText()).isEqualTo("Aysel Onlayn");
        assertThat(online.path("bookedName").isNull()).isTrue();
        assertThat(card(UUID.fromString(online.path("client").path("id").asText())).path("visitsCount").asInt()).isZero();
    }

    @Test
    void s9_theSearchDoesNotFindTheDeletedClient() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        client(master, "Nigar", phone());
        assertThat(totalClients(null)).isEqualTo(2);
        assertThat(totalClients("Aysel")).isEqualTo(1);

        assertDeleted(client);

        assertThat(totalClients("Aysel")).isZero();
        assertThat(totalClients(PHONE)).isZero();
        assertThat(totalClients(null)).isEqualTo(1);
    }

    @Test
    void s10_anAppointmentWithoutAClientIsListedInConflictsAndTakesItsTime() throws Exception {
        UUID id = withoutClient();
        // Outside the working hours 10:00–18:00 of the next day.
        JsonNode moved = appointment(edit(id, "{\"startsAt\":\"" + baku("2026-12-01T08:00") + "\"}"));
        assertThat(moved.path("client").isNull()).isTrue();

        JsonNode listed = json(send(get("/v1/appointments").param("from", "2026-12-01").param("to", "2026-12-01"))).path("items");
        assertThat(listed).hasSize(1);
        SpecSchemaContract.assertConforms("Appointment", listed.get(0).toString());
        assertThat(listed.get(0).path("id").asText()).isEqualTo(id.toString());
        assertThat(listed.get(0).path("client").isNull()).isTrue();
        assertThat(appointment(fetch(id)).path("client").isNull()).isTrue();

        MvcResult conflicts = send(get("/v1/me/schedule-conflicts"));
        JsonNode items = SpecSchemaContract.assertConforms("ScheduleConflictsResponse", conflicts.getResponse().getContentAsString()).path("items");
        assertThat(items).hasSize(1);
        assertThat(items.get(0).path("appointmentId").asText()).isEqualTo(id.toString());
        assertThat(items.get(0).has("client")).isTrue();
        assertThat(items.get(0).path("client").isNull()).isTrue();

        error(create("{\"name\":\"Kamran\"}", "client", "2026-12-01T08:30"), 409, "APPOINTMENT_OVERLAP");

        // Rule 14: the public page does not offer its time either.
        appointment(edit(id, "{\"startsAt\":\"" + baku(WEDNESDAY_10) + "\"}"));
        error(book(master, body(master, WEDNESDAY_10)), 409, "SLOT_UNAVAILABLE");
    }

    @Test
    void s11_anAppointmentWithoutAClientIsEditedLikeAnyOther() throws Exception {
        UUID id = withoutClient();
        JsonNode noted = appointment(edit(id, "{\"notes\":\"yeni\"}"));
        assertThat(noted.path("client").isNull()).isTrue();
        assertThat(noted.path("notes").asText()).isEqualTo("yeni");

        String kamran = "{\"client\":{\"name\":\"Kamran\"}}";
        String first = appointment(edit(id, kamran)).path("client").path("id").asText();
        assertThat(appointment(edit(id, kamran)).path("client").path("id").asText()).isEqualTo(first);
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", master.business())).isEqualTo(1);

        UUID second = withoutClient();
        assertThat(appointment(edit(second, "{\"clientId\":\"" + first + "\"}")).path("client").path("id").asText()).isEqualTo(first);

        UUID third = withoutClient();
        appointment(status(third, "completed"));
        JsonNode priced = appointment(edit(third, "{\"priceAmount\":\"55.00\"}"));
        assertThat(priced.path("priceAmount").asText()).isEqualTo("55.00");
        assertThat(priced.path("client").isNull()).isTrue();
    }

    // ───────────── refusals ─────────────

    @Test
    void s12_aFutureAppointmentBlocksUntilItIsCancelled() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        jdbc.update("UPDATE clients SET notes = 'qeyd' WHERE id = ?", client);
        onlinePast(PHONE, "Aysel Məmmədova");
        UUID future = UUID.randomUUID();
        insert(future, master, client, "scheduled", clock.instant().plus(Duration.ofMinutes(1)), "20.00");
        String before = snapshot();

        JsonNode refused = error(delete(client), 409, "CLIENT_HAS_APPOINTMENTS");

        assertThat(refused.has("details")).isFalse();
        assertThat(snapshot()).isEqualTo(before);
        assertThat(events()).isZero();

        appointment(status(future, "cancelled"));
        assertDeleted(client);
    }

    @Test
    void s13_aRepeatedRequestIsNotFoundAndWritesNoSecondEvent() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        assertDeleted(client);
        // The phone may already belong to a new client: the repeat does not touch it.
        UUID next = client(master, "Kamran", PHONE);

        error(delete(client), 404, "NOT_FOUND");

        assertThat(events()).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM clients WHERE id = ? AND phone_number = ?", next, PHONE)).isEqualTo(1);
    }

    @Test
    void s14_aDeletedClientIsNotFoundEverywhere() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        UUID id = row(master, client, "scheduled", PAST, "20.00");
        assertDeleted(client);

        String url = "/v1/clients/" + client;
        error(send(get(url)), 404, "NOT_FOUND");
        error(send(patch(url).contentType(MediaType.APPLICATION_JSON).content("{\"name\":\"Kamran\"}")), 404, "NOT_FOUND");
        error(send(get(url + "/appointments")), 404, "NOT_FOUND");
        error(create("\"" + client + "\"", "clientId", "2026-12-01T10:00"), 404, "CLIENT_NOT_FOUND");
        error(edit(id, "{\"clientId\":\"" + client + "\"}"), 404, "CLIENT_NOT_FOUND");
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", master.business())).isEqualTo(1);
    }

    @Test
    void s15_aFailedEventRollsEverythingBack() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        onlinePast(PHONE, "Aysel Məmmədova");
        String before = snapshot();
        jdbc.execute("CREATE FUNCTION client02_fail() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'client02_fail'; END $$");
        jdbc.execute("CREATE TRIGGER client02_fail BEFORE INSERT ON domain_events FOR EACH ROW WHEN (NEW.entity_id = '" + client
                + "') EXECUTE FUNCTION client02_fail()");
        try {
            error(delete(client), 500, "INTERNAL_ERROR");
        } finally {
            jdbc.execute("DROP TRIGGER client02_fail ON domain_events");
            jdbc.execute("DROP FUNCTION client02_fail()");
        }
        assertThat(snapshot()).isEqualTo(before);
        assertDeleted(client);
    }

    // ───────────── parallel requests ─────────────

    @Test
    void s16_twoParallelDeletionsGiveOneDeletedAndOneNotFound() throws Exception {
        for (int i = 0; i < ROUNDS; i++) {
            UUID client = client(master, "Aysel", phone());
            row(master, client, "completed", PAST, "20.00");

            assertThat(parallel(() -> delete(client), () -> delete(client))).containsExactlyInAnyOrder(204, 404);

            assertThat(count("SELECT count(*) FROM domain_events WHERE event_type = 'client.deleted' AND entity_id = ?", client)).isEqualTo(1);
        }
    }

    @Test
    void s16_aParallelNewAppointmentEitherBlocksTheDeletionOrFindsNoClient() throws Exception {
        for (int i = 0; i < ROUNDS; i++) {
            UUID client = client(master, "Aysel", phone());
            String at = "2026-12-%02dT10:00".formatted(i + 1);

            assertThat(parallel(() -> delete(client), () -> create("\"" + client + "\"", "clientId", at)))
                    .isIn(List.of(409, 201), List.of(204, 404));

            assertNoFutureAppointmentWithoutClient();
        }
    }

    @Test
    void s16_aParallelEditGivingTheClientAFutureAppointmentEitherBlocksTheDeletionOrFindsNoClient() throws Exception {
        UUID other = client(master, "Nigar", phone());
        for (int i = 0; i < ROUNDS; i++) {
            UUID client = client(master, "Aysel", phone());
            UUID id = row(master, other, "scheduled", "2026-12-%02dT10:00".formatted(i + 1), "20.00");

            assertThat(parallel(() -> delete(client), () -> edit(id, "{\"clientId\":\"" + client + "\"}")))
                    .isIn(List.of(409, 200), List.of(204, 404));

            assertNoFutureAppointmentWithoutClient();
        }
    }

    @Test
    void s16_aParallelMoveOfAPastAppointmentIntoTheFutureKeepsTheAppointment() throws Exception {
        for (int i = 0; i < ROUNDS; i++) {
            UUID client = client(master, "Aysel", phone());
            UUID id = row(master, client, "scheduled", PAST, "20.00");
            String at = baku("2026-12-%02dT10:00".formatted(i + 1)).toString();

            List<Integer> statuses = parallel(() -> delete(client), () -> edit(id, "{\"startsAt\":\"" + at + "\"}"));

            assertThat(statuses).isIn(List.of(409, 200), List.of(204, 200));
            assertThat(appointment(fetch(id)).path("client").isNull()).isEqualTo(statuses.get(0) == 204);
        }
    }

    @Test
    void s16_aParallelOnlineBookingEitherBlocksTheDeletionOrCreatesANewClient() throws Exception {
        for (int i = 0; i < ROUNDS; i++) {
            Master each = master();
            String bearer = token(each);
            String phone = phone();
            UUID client = client(each, "Aysel", phone);

            List<Integer> statuses = parallel(() -> delete(client, bearer), () -> book(each, body(each, WEDNESDAY_10, "Aysel", phone)));

            assertThat(statuses).isIn(List.of(409, 201), List.of(204, 201));
            assertThat(count("SELECT count(*) FROM appointments a JOIN clients c ON c.id = a.client_id WHERE a.business_id = ? "
                    + "AND (c.id = ?) = ?", each.business(), client, statuses.get(0) == 409)).isEqualTo(1);
        }
    }

    /** The edit of a client takes no business lock: the deletion waits for the row lock and erases the hash of the new phone. */
    @Test
    void s16_anUnfinishedPhoneChangeIsSeenByTheDeletion() throws Exception {
        UUID client = client(master, "Aysel", null);
        UUID other = client(master, "Nigar", phone());
        UUID moved = onlinePast(PHONE, "Aysel Məmmədova");
        jdbc.update("UPDATE appointments SET client_id = ? WHERE id = ?", other, moved);
        jdbc.update("DELETE FROM clients WHERE business_id = ? AND phone_number = ?", master.business(), PHONE);
        ExecutorService pool = Executors.newSingleThreadExecutor();
        try {
            Future<MvcResult> deletion = tx.execute(status -> {
                jdbc.update("UPDATE clients SET phone_number = ? WHERE id = ?", PHONE, client);
                Future<MvcResult> started = pool.submit(() -> delete(client));
                awaitLockWait();
                return started;
            });
            assertThat(deletion.get(30, TimeUnit.SECONDS).getResponse().getStatus()).isEqualTo(204);
        } finally {
            pool.shutdownNow();
        }
        assertThat(online(moved).get("client_phone_hash")).isNull();
        assertThat(appointment(fetch(moved)).path("bookedName").isNull()).isTrue();
    }

    // ───────────── security ─────────────

    @Test
    void s17_anotherMastersClientLooksLikeAnUnknownOne() throws Exception {
        Master other = master();
        UUID foreign = client(other, "Aysel", PHONE);
        UUID appointment = row(other, foreign, "completed", PAST, "20.00");

        ObjectNode forForeign = (ObjectNode) error(delete(foreign), 404, "NOT_FOUND");
        ObjectNode forUnknown = (ObjectNode) error(delete(UUID.randomUUID()), 404, "NOT_FOUND");
        UUID gone = client(master, "Kamran", null);
        assertDeleted(gone);
        ObjectNode forDeleted = (ObjectNode) error(delete(gone), 404, "NOT_FOUND");

        assertThat(forForeign.without("traceId").toString()).isEqualTo(forUnknown.without("traceId").toString())
                .isEqualTo(forDeleted.without("traceId").toString());
        assertThat(count("SELECT count(*) FROM appointments WHERE id = ? AND client_id = ? AND notes = 'Qzxnotesmarker'",
                appointment, foreign)).isEqualTo(1);
        assertThat(count("SELECT count(*) FROM domain_events WHERE entity_id = ?", foreign)).isZero();
    }

    @Test
    void s18_withoutATokenIsUnauthorized() throws Exception {
        UUID client = client(master, "Aysel", PHONE);
        error(mvc.perform(request(HttpMethod.DELETE, "/v1/clients/" + client)).andReturn(), 401, "UNAUTHORIZED");
        assertThat(count("SELECT count(*) FROM clients WHERE id = ?", client)).isEqualTo(1);
    }

    @Test
    void s19_nothingAboutTheClientIsLoggedOrPutIntoTheEvent(CapturedOutput output) throws Exception {
        String phone = "+994557779911";
        UUID client = client(master, "Qzxnamemarker", phone);
        onlinePast(phone, "Qzxbookedmarker");
        UUID future = row(master, client, "scheduled", "2026-12-01T10:00", "20.00");
        error(delete(client), 409, "CLIENT_HAS_APPOINTMENTS");
        appointment(status(future, "cancelled"));

        assertDeleted(client);
        error(delete(client), 404, "NOT_FOUND");

        assertThat(output.getAll()).contains("\"path\":\"/v1/clients/" + client + "\"").doesNotContain("Qzxnamemarker")
                .doesNotContain("Qzxbookedmarker").doesNotContain("Qzxnotesmarker").doesNotContain("557779911")
                .doesNotContain(hasher.hash(phone));
        Map<String, Object> event = jdbc.queryForMap("SELECT entity_id, actor_user_id, properties::text AS properties FROM domain_events "
                + "WHERE business_id = ? AND event_type = 'client.deleted'", master.business());
        assertThat(event).containsEntry("entity_id", client).containsEntry("actor_user_id", master.owner()).containsEntry("properties", "{}");
    }

    // ───────────── requests ─────────────

    private MvcResult send(MockHttpServletRequestBuilder builder) throws Exception {
        return mvc.perform(builder.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andReturn();
    }

    private MvcResult delete(UUID client) throws Exception {
        return delete(client, token);
    }

    private MvcResult delete(UUID client, String bearer) throws Exception {
        return mvc.perform(request(HttpMethod.DELETE, "/v1/clients/" + client).header(HttpHeaders.AUTHORIZATION, "Bearer " + bearer)).andReturn();
    }

    private void assertDeleted(UUID client) throws Exception {
        MvcResult result = delete(client);
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(204);
    }

    private MvcResult fetch(UUID id) throws Exception {
        return send(get("/v1/appointments/" + id));
    }

    private MvcResult edit(UUID id, String body) throws Exception {
        return send(patch("/v1/appointments/" + id).contentType(MediaType.APPLICATION_JSON).content(body));
    }

    private MvcResult status(UUID id, String status) throws Exception {
        return send(post("/v1/appointments/" + id + "/status").contentType(MediaType.APPLICATION_JSON).content("{\"status\":\"" + status + "\"}"));
    }

    /** {@code property} is {@code client} or {@code clientId}. */
    private MvcResult create(String value, String property, String localStart) throws Exception {
        return send(post("/v1/appointments").contentType(MediaType.APPLICATION_JSON).content("{\"" + property + "\":" + value
                + ",\"serviceId\":\"" + master.service() + "\",\"startsAt\":\"" + baku(localStart) + "\"}"));
    }

    private static JsonNode json(MvcResult result) throws Exception {
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(200);
        return JSON.readTree(result.getResponse().getContentAsString());
    }

    private static JsonNode appointment(MvcResult result) throws Exception {
        String content = result.getResponse().getContentAsString();
        assertThat(result.getResponse().getStatus()).as(content).isIn(200, 201);
        return SpecSchemaContract.assertConforms("Appointment", content);
    }

    private JsonNode card(UUID client) throws Exception {
        return json(send(get("/v1/clients/" + client)));
    }

    private int totalClients(String query) throws Exception {
        MockHttpServletRequestBuilder builder = get("/v1/clients");
        return json(send(query == null ? builder : builder.param("query", query))).path("totalItems").asInt();
    }

    private BigDecimal income() throws Exception {
        BigDecimal sum = BigDecimal.ZERO;
        for (JsonNode item : json(send(get("/v1/appointments").param("from", "2026-11-20").param("to", "2026-11-30").param("status", "completed")))
                .path("items")) {
            sum = sum.add(new BigDecimal(item.path("priceAmount").asText()));
        }
        return sum;
    }

    /** Statuses in the order of the calls, started at the same moment. */
    private static List<Integer> parallel(Callable<MvcResult> first, Callable<MvcResult> second) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        CyclicBarrier barrier = new CyclicBarrier(2);
        try {
            List<Future<MvcResult>> futures = new ArrayList<>();
            for (Callable<MvcResult> call : List.of(first, second)) {
                futures.add(pool.submit(() -> {
                    barrier.await(10, TimeUnit.SECONDS);
                    return call.call();
                }));
            }
            return List.of(futures.get(0).get(60, TimeUnit.SECONDS).getResponse().getStatus(),
                    futures.get(1).get(60, TimeUnit.SECONDS).getResponse().getStatus());
        } finally {
            pool.shutdownNow();
        }
    }

    // ───────────── data ─────────────

    private UUID client(Master owner, String name, String phone) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number) VALUES (?, ?, ?, ?)", id, owner.business(), name, phone);
        return id;
    }

    private UUID row(Master owner, UUID client, String status, String localStart, String price) {
        UUID id = UUID.randomUUID();
        insert(id, owner, client, status, baku(localStart), price);
        return id;
    }

    private void insert(UUID id, Master owner, UUID client, String status, Instant startsAt, String price) {
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, starts_at, ends_at, "
                        + "status, source, notes) VALUES (?, ?, ?, 'Manikür', 60, ?::numeric, ?, ?, ?, 'manual', 'Qzxnotesmarker')", id, owner.business(),
                client, price, Timestamp.from(startsAt), Timestamp.from(startsAt.plus(Duration.ofMinutes(60))), status);
    }

    /** A past scheduled appointment whose client was deleted through the API. */
    private UUID withoutClient() throws Exception {
        UUID client = client(master, "Aysel", null);
        UUID id = row(master, client, "scheduled", PAST, "20.00");
        assertDeleted(client);
        return id;
    }

    private UUID onlinePast(String phone, String name) throws Exception {
        return onlinePast(master, phone, name);
    }

    /** Booked on the public page, then moved into the past in the database. */
    private UUID onlinePast(Master owner, String phone, String name) throws Exception {
        UUID id = UUID.fromString(created(book(owner, body(owner, WEDNESDAY_10, name, phone))).path("bookingId").asText());
        jdbc.update("UPDATE appointments SET starts_at = starts_at - interval '7 days', ends_at = ends_at - interval '7 days' WHERE id = ?", id);
        return id;
    }

    private Map<String, Object> online(UUID id) {
        return jdbc.queryForMap("SELECT * FROM online_bookings WHERE appointment_id = ?", id);
    }

    /** All client data of the master as text. */
    private String snapshot() {
        return jdbc.queryForObject("SELECT (SELECT string_agg(c::text, ';' ORDER BY id) FROM clients c WHERE business_id = b.id) || "
                + "(SELECT string_agg(a::text, ';' ORDER BY id) FROM appointments a WHERE business_id = b.id) || "
                + "(SELECT string_agg(o::text, ';' ORDER BY appointment_id) FROM online_bookings o WHERE business_id = b.id) "
                + "FROM businesses b WHERE id = ?", String.class, master.business());
    }

    private long events() {
        return count("SELECT count(*) FROM domain_events WHERE business_id = ? AND event_type = 'client.deleted'", master.business());
    }

    private void assertNoFutureAppointmentWithoutClient() {
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ? AND client_id IS NULL AND status = 'scheduled' "
                + "AND starts_at > ?", master.business(), Timestamp.from(clock.instant()))).isZero();
    }

    /** Until the deletion waits for a row that this transaction holds. */
    private void awaitLockWait() {
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(20);
        while (count("SELECT count(*) FROM pg_locks WHERE NOT granted") == 0) {
            assertThat(System.nanoTime()).as("the deletion waits for the client row").isLessThan(deadline);
            Thread.onSpinWait();
        }
    }
}
