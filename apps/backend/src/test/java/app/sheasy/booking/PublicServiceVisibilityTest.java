package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * FB-05, D-107: a service is public only when {@code is_active AND public_visible}. A hidden service is invisible and
 * unbookable online and answers exactly like an inactive or unknown one; the master side is not filtered.
 */
class PublicServiceVisibilityTest extends BookingTestBase {

    // ───────────── AC20–AC23: auto-saved service is hidden until shown ─────────────

    @Test
    void autoSavedServiceIsHiddenAndAnswersLikeAnInactiveOrUnknownOne() throws Exception {
        Master m = master();
        UUID hidden = customAppointment(m, "Aysel xanım üçün", "2026-12-03T10:00");
        UUID inactive = insertService(m.business(), "Köhnə", true, false);

        assertThat(serviceIds(publicMaster(m))).containsExactly(m.service().toString());
        assertThat(publicMasterBody(m)).doesNotContain("Aysel xanım üçün", "publicVisible", "isActive");

        String slotsHidden = notFound(slots(m, hidden));
        assertThat(slotsHidden).isEqualTo(notFound(slots(m, inactive))).isEqualTo(notFound(slots(m, UUID.randomUUID())));
        String bookHidden = notFound(book(m, bodyFor(m, hidden)));
        assertThat(bookHidden).isEqualTo(notFound(book(m, bodyFor(m, inactive))))
                .isEqualTo(notFound(book(m, bodyFor(m, UUID.randomUUID()))));
        assertThat(slotsHidden).doesNotContain("Aysel", "publicVisible", "isActive");
        assertThat(count("SELECT count(*) FROM online_bookings WHERE business_id = ?", m.business())).isZero();
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ? AND source = 'online'", m.business())).isZero();
        assertThat(count("SELECT count(*) FROM clients WHERE business_id = ?", m.business())).isEqualTo(1);
    }

    @Test
    void showingTheServiceMakesItPublicAndBookableAndHidingItAgainRemovesIt() throws Exception {
        Master m = master();
        UUID id = customAppointment(m, "Saç boyama", "2026-12-03T10:00");
        JsonNode before = serviceOf(m, id);

        JsonNode shown = patchService(m, id, "{\"publicVisible\":true}", 200);
        assertThat(shown.path("publicVisible").asBoolean()).isTrue();
        assertThat(shown.path("isActive").asBoolean()).isTrue();
        for (String field : List.of("name", "durationMinutes", "priceAmount", "createdAt")) {
            assertThat(shown.path(field)).as(field).isEqualTo(before.path(field));
        }
        assertThat(serviceIds(publicMaster(m))).containsExactlyInAnyOrder(m.service().toString(), id.toString());
        assertThat(slots(m, id).getResponse().getStatus()).isEqualTo(200);
        created(book(m, bodyFor(m, id)));

        patchService(m, id, "{\"publicVisible\":false}", 200);
        assertThat(serviceIds(publicMaster(m))).containsExactly(m.service().toString());
        notFound(slots(m, id));
    }

    // ───────────── AC24–AC25: POST/PATCH /v1/services ─────────────

    @Test
    void createDefaultsToVisibleAndAcceptsHidden() throws Exception {
        Master m = master();
        JsonNode visible = createService(m, "{\"name\":\"Pedikür\",\"durationMinutes\":30,\"priceAmount\":\"5\"}");
        JsonNode hidden = createService(m, "{\"name\":\"Qaş\",\"durationMinutes\":30,\"priceAmount\":\"5\",\"publicVisible\":false}");

        assertThat(visible.path("publicVisible").asBoolean()).isTrue();
        assertThat(hidden.path("publicVisible").asBoolean()).isFalse();
        assertThat(serviceIds(publicMaster(m))).containsExactlyInAnyOrder(m.service().toString(), visible.path("id").asText());
    }

    @Test
    void publicVisibleThatIsNotABooleanIsRejected() throws Exception {
        Master m = master();
        for (String value : List.of("\"yes\"", "1", "null")) {
            invalid(master(m, post("/v1/services").content(
                    "{\"name\":\"A\",\"durationMinutes\":15,\"priceAmount\":\"1\",\"publicVisible\":" + value + "}")));
            invalid(master(m, patch("/v1/services/" + m.service()).content("{\"publicVisible\":" + value + "}")));
        }
    }

    // ───────────── AC26–AC27: readiness and the master side ─────────────

    @Test
    void onlyHiddenServicesMeanNotReadyAndTheMasterStillSeesAndUsesThem() throws Exception {
        Master m = master();
        patchService(m, m.service(), "{\"publicVisible\":false}", 200);

        assertThat(missing(m)).contains("services");
        JsonNode page = publicMaster(m);
        assertThat(page.path("bookingAvailable").asBoolean()).isFalse();
        assertThat(page.path("services")).isEmpty();

        for (String path : List.of("/v1/services", "/v1/services?active=true")) {
            JsonNode items = JSON.readTree(master(m, get(path)).getResponse().getContentAsString()).path("items");
            assertThat(items).hasSize(1);
            assertThat(items.get(0).path("publicVisible").asBoolean()).isFalse();
        }
        MvcResult appointment = master(m, post("/v1/appointments").content("{\"client\":{\"name\":\"Aysel\"},\"serviceId\":\""
                + m.service() + "\",\"startsAt\":\"" + baku("2026-12-03T10:00") + "\"}"));
        assertThat(appointment.getResponse().getStatus()).as(appointment.getResponse().getContentAsString()).isEqualTo(201);

        patchService(m, m.service(), "{\"publicVisible\":true}", 200);
        assertThat(missing(m)).doesNotContain("services");
    }

    // ───────────── AC29: isolation ─────────────

    @Test
    void anotherBusinessCannotShowOrUseAHiddenService() throws Exception {
        Master a = master();
        Master b = master();
        UUID hidden = customAppointment(a, "Saç boyama", "2026-12-03T10:00");

        MvcResult foreign = master(b, patch("/v1/services/" + hidden).content("{\"publicVisible\":true}"));
        assertThat(foreign.getResponse().getStatus()).isEqualTo(404);
        assertThat(count("SELECT count(*) FROM services WHERE id = ? AND NOT public_visible", hidden)).isEqualTo(1);
        notFound(slots(b, hidden));
    }

    // The fixture service has the DB now() as created_at and API services the fixed test clock, so the public order
    // (createdAt asc, covered by PublicMastersApiTest) is not asserted here.

    // ───────────── helpers ─────────────

    /** Creates an appointment with «Başqa xidmət» through the API; returns the auto-saved service id. */
    private UUID customAppointment(Master m, String name, String localStart) throws Exception {
        MvcResult result = master(m, post("/v1/appointments").content("{\"client\":{\"name\":\"Aysel\"},\"serviceName\":"
                + JSON.writeValueAsString(name) + ",\"durationMinutes\":60,\"priceAmount\":\"40\",\"startsAt\":\""
                + baku(localStart) + "\"}"));
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(201);
        return UUID.fromString(JSON.readTree(result.getResponse().getContentAsString()).path("serviceId").asText());
    }

    private UUID insertService(UUID business, String name, boolean visible, boolean active) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO services (id, business_id, name, duration_minutes, price_amount, is_active, public_visible) "
                + "VALUES (?, ?, ?, 60, 10, ?, ?)", id, business, name, active, visible);
        return id;
    }

    private JsonNode createService(Master m, String body) throws Exception {
        MvcResult result = master(m, post("/v1/services").content(body));
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(201);
        return JSON.readTree(result.getResponse().getContentAsString());
    }

    private JsonNode patchService(Master m, UUID id, String body, int status) throws Exception {
        MvcResult result = master(m, patch("/v1/services/" + id).content(body));
        assertThat(result.getResponse().getStatus()).as(result.getResponse().getContentAsString()).isEqualTo(status);
        return JSON.readTree(result.getResponse().getContentAsString());
    }

    private JsonNode serviceOf(Master m, UUID id) throws Exception {
        for (JsonNode item : JSON.readTree(master(m, get("/v1/services")).getResponse().getContentAsString()).path("items")) {
            if (item.path("id").asText().equals(id.toString())) {
                return item;
            }
        }
        throw new AssertionError("service not listed: " + id);
    }

    private List<String> missing(Master m) throws Exception {
        List<String> missing = new ArrayList<>();
        JSON.readTree(master(m, get("/v1/me")).getResponse().getContentAsString()).path("bookingReadiness").path("missing")
                .forEach(item -> missing.add(item.asText()));
        return missing;
    }

    private MvcResult master(Master m, MockHttpServletRequestBuilder request) throws Exception {
        return mvc.perform(request.contentType(MediaType.APPLICATION_JSON)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))).andReturn();
    }

    private String publicMasterBody(Master m) throws Exception {
        MvcResult result = mvc.perform(get("/v1/public/masters/" + m.slug()).with(r -> {
            r.setRemoteAddr(randomIp());
            return r;
        })).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        return result.getResponse().getContentAsString();
    }

    private JsonNode publicMaster(Master m) throws Exception {
        return JSON.readTree(publicMasterBody(m));
    }

    private static List<String> serviceIds(JsonNode page) {
        return page.path("services").findValuesAsText("id");
    }

    private MvcResult slots(Master m, UUID serviceId) throws Exception {
        return mvc.perform(get("/v1/public/masters/" + m.slug() + "/slots").param("serviceId", serviceId.toString())
                .param("from", "2026-12-02").param("to", "2026-12-02").with(r -> {
                    r.setRemoteAddr(randomIp());
                    return r;
                })).andReturn();
    }

    private static Map<String, Object> bodyFor(Master m, UUID serviceId) {
        Map<String, Object> body = body(m, WEDNESDAY_10);
        body.put("serviceId", serviceId.toString());
        return body;
    }

    /** {@code 404 SERVICE_NOT_FOUND}; returns the body without the per-request {@code traceId}, for byte comparison. */
    private static String notFound(MvcResult result) throws Exception {
        ObjectNode json = (ObjectNode) error(result, 404, "SERVICE_NOT_FOUND");
        assertThat(json.path("message").asText()).isEqualTo("Service not found");
        json.remove("traceId");
        return JSON.writeValueAsString(json);
    }

    private static void invalid(MvcResult result) throws Exception {
        JsonNode json = error(result, 400, "VALIDATION_ERROR");
        assertThat(json.path("details").path("fields").findValuesAsText("field")).containsExactly("publicVisible");
    }
}
