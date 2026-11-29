package app.sheasy.business;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.sheasy.security.JwtService;
import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;

/** PROFILE-06 AC: {@code BusinessContext} resolves the caller's single owner membership; none → 401 UNAUTHORIZED. */
class BusinessContextTest extends IntegrationTest {

    private static final String PROBE = "/v1/test/business";

    @Autowired
    JwtService jwtService;

    @Test
    void returnsTheBusinessOfTheOwnerMembership() throws Exception {
        UUID user = createUser();
        UUID business = createBusiness(user);
        createBusiness(createUser()); // another business must not leak in

        mvc.perform(get(PROBE).header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(user)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.businessId").value(business.toString()))
                .andExpect(jsonPath("$.role").value("owner"));
    }

    @Test
    void userWithoutMembershipIsUnauthorized() throws Exception {
        String body = mvc.perform(get(PROBE).header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(createUser())))
                .andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.CACHE_CONTROL, "no-store"))
                .andReturn().getResponse().getContentAsString();
        assertThat(ErrorResponseContract.assertConforms(body).path("code").asText()).isEqualTo("UNAUTHORIZED");
    }

    @Test
    void userWhoseMembershipWasRemovedIsUnauthorized() throws Exception {
        UUID user = createUser();
        UUID business = createBusiness(user);
        String token = jwtService.issueAccessToken(user);
        jdbc.update("DELETE FROM businesses WHERE id = ?", business);

        mvc.perform(get(PROBE).header(HttpHeaders.AUTHORIZATION, "Bearer " + token)).andExpect(status().isUnauthorized());
    }

    /** R1 invariant broken (two memberships): a data error, so a generic 500 without details (QA PROFILE-06 backlog п.4). */
    @Test
    void userWithTwoMembershipsIsInternalErrorWithoutDetails() throws Exception {
        UUID user = createUser();
        createBusiness(user);
        createBusiness(user);

        String body = mvc.perform(get(PROBE).header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(user)))
                .andExpect(status().isInternalServerError())
                .andReturn().getResponse().getContentAsString();
        com.fasterxml.jackson.databind.JsonNode json = ErrorResponseContract.assertConforms(body);
        assertThat(json.path("code").asText()).isEqualTo("INTERNAL_ERROR");
        assertThat(json.has("details")).isFalse();
        assertThat(body).doesNotContain("membership").doesNotContain(user.toString());
    }
}
