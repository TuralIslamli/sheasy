package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * SUP-T5: a business blocked by support ({@code businesses.blocked_at}, set via SQL) answers on every public endpoint
 * exactly like an unknown slug, the master's app keeps working and cannot lift the block, the slug stays taken.
 */
class BusinessBlockTest extends BookingTestBase {

    private static final String WEDNESDAY = "2026-12-02";

    @Test
    void blockedMasterLooksLikeAnUnknownSlugOnEveryPublicEndpoint() throws Exception {
        Master m = master();
        String old = "old-" + m.slug();
        jdbc.update("INSERT INTO business_slugs (slug, business_id, source) VALUES (?, ?, 'manual')", old, m.business());
        block(m);

        for (String slug : List.of(m.slug(), old, m.slug().toUpperCase())) {
            assertSameAsUnknown(send(get("/v1/public/masters/" + slug)), send(get("/v1/public/masters/no-such-master")));
            assertSameAsUnknown(send(slots(slug, m)), send(slots("no-such-master", m)));
            assertSameAsUnknown(book(slug, body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), randomIp()),
                    book("no-such-master", body(m, WEDNESDAY_10), uniqueKey(), uniqueKey(), randomIp()));
        }
        assertThat(count("SELECT count(*) FROM appointments WHERE business_id = ?", m.business())).isZero();
    }

    /** Leyla: web redirects an old slug (308) only on a 200 that names the current slug; blocked must not leak it. */
    @Test
    void oldSlugOfABlockedMasterGivesNoRedirectTarget() throws Exception {
        Master m = master();
        String current = "blk-" + m.slug();
        MvcResult changed = mvc.perform(put("/v1/me/profile/slug").header(HttpHeaders.AUTHORIZATION, "Bearer " + token(m))
                .contentType(MediaType.APPLICATION_JSON).content("{\"slug\":\"" + current + "\"}")).andReturn();
        assertThat(changed.getResponse().getStatus()).as(changed.getResponse().getContentAsString()).isEqualTo(200);
        block(m);

        for (String slug : List.of(m.slug(), current)) {
            MvcResult result = send(get("/v1/public/masters/" + slug));
            assertSameAsUnknown(result, send(get("/v1/public/masters/no-such-master")));
            assertThat(result.getResponse().getContentAsString()).doesNotContain(current);
            assertThat(result.getResponse().getHeader(HttpHeaders.LOCATION)).isNull();
        }
    }

    @Test
    void unblockedMasterIsPublicAgain() throws Exception {
        Master m = master();
        block(m);
        jdbc.update("UPDATE businesses SET blocked_at = NULL WHERE id = ?", m.business());

        assertThat(send(get("/v1/public/masters/" + m.slug())).getResponse().getStatus()).isEqualTo(200);
        created(book(m, body(m, WEDNESDAY_10)));
    }

    @Test
    void masterAppKeepsWorkingAndProfilePatchCannotLiftTheBlock() throws Exception {
        Master m = master();
        block(m);
        String bearer = "Bearer " + token(m);

        MvcResult me = mvc.perform(get("/v1/me").header(HttpHeaders.AUTHORIZATION, bearer)).andReturn();
        assertThat(me.getResponse().getStatus()).as(me.getResponse().getContentAsString()).isEqualTo(200);

        MvcResult patched = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, bearer)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"displayName\":\"Aynur Studio\",\"bookingEnabled\":false}")).andReturn();
        assertThat(patched.getResponse().getStatus()).as(patched.getResponse().getContentAsString()).isEqualTo(200);
        patched = mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, bearer)
                .contentType(MediaType.APPLICATION_JSON).content("{\"bookingEnabled\":true}")).andReturn();
        assertThat(patched.getResponse().getStatus()).as(patched.getResponse().getContentAsString()).isEqualTo(200);
        // Not part of UpdateProfileRequest: ignored or rejected, never written.
        mvc.perform(patch("/v1/me/profile").header(HttpHeaders.AUTHORIZATION, bearer)
                .contentType(MediaType.APPLICATION_JSON).content("{\"blockedAt\":null,\"blocked_at\":null}")).andReturn();

        assertThat(jdbc.queryForObject("SELECT blocked_at IS NOT NULL FROM businesses WHERE id = ?", Boolean.class,
                m.business())).isTrue();
        error(send(get("/v1/public/masters/" + m.slug())), 404, "MASTER_NOT_FOUND");
    }

    @Test
    void slugOfABlockedMasterStaysTaken() throws Exception {
        Master blocked = master();
        block(blocked);
        Master other = master();

        MvcResult result = mvc.perform(get("/v1/me/profile/slug-availability").param("slug", blocked.slug())
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token(other))).andReturn();
        assertThat(result.getResponse().getStatus()).isEqualTo(200);
        assertThat(JSON.readTree(result.getResponse().getContentAsString()).path("reason").asText()).isEqualTo("taken");
    }

    private void block(Master m) {
        jdbc.update("UPDATE businesses SET blocked_at = now() WHERE id = ?", m.business());
    }

    /** Same status and body as for a slug that never existed, and not publicly cacheable. */
    private static void assertSameAsUnknown(MvcResult blocked, MvcResult unknown) throws Exception {
        // traceId differs per request; everything else must be identical.
        JsonNode blockedBody = ((ObjectNode) error(blocked, 404, "MASTER_NOT_FOUND")).without("traceId");
        JsonNode unknownBody = ((ObjectNode) error(unknown, 404, "MASTER_NOT_FOUND")).without("traceId");
        assertThat(blockedBody).isEqualTo(unknownBody);
        assertThat(String.valueOf(blocked.getResponse().getHeader(HttpHeaders.CACHE_CONTROL))).doesNotContain("public");
    }

    private static MockHttpServletRequestBuilder slots(String slug, Master m) {
        return get("/v1/public/masters/" + slug + "/slots").param("serviceId", m.service().toString())
                .param("from", WEDNESDAY).param("to", WEDNESDAY);
    }

    private MvcResult send(MockHttpServletRequestBuilder request) throws Exception {
        return mvc.perform(request.with(r -> {
            r.setRemoteAddr(randomIp());
            return r;
        })).andReturn();
    }
}
