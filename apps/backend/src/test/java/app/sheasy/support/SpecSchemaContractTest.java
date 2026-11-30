package app.sheasy.support;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;

/** The response validator itself, against the real spec: valid bodies pass, each kind of mismatch fails. */
class SpecSchemaContractTest {

    private static final String SESSION = "{\"accessToken\":\"a\",\"refreshToken\":\"r\",\"tokenType\":\"Bearer\","
            + "\"expiresInSeconds\":900,\"refreshExpiresInSeconds\":2592000%s}";

    @Test
    void validBodiesPass() {
        assertThatCode(() -> {
            SpecSchemaContract.assertConforms("LegalVersions", "{\"termsVersion\":\"2026-12-01\",\"privacyPolicyVersion\":\"2026-12-01\"}");
            SpecSchemaContract.assertConforms("OtpChallengeResponse", "{\"challengeId\":\"4b1f0a7e-1c2d-4e5f-8a9b-0c1d2e3f4a5b\","
                    + "\"expiresInSeconds\":600,\"resendAvailableInSeconds\":60}");
            SpecSchemaContract.assertConforms("AuthTokensResponse", SESSION.formatted(""));
            SpecSchemaContract.assertConforms("AuthSessionResponse", SESSION.formatted(",\"isNewUser\":true"));
        }).doesNotThrowAnyException();
    }

    @Test
    void missingRequiredFieldOfAnAllOfPartFails() {
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("AuthSessionResponse", SESSION.formatted("")))
                .hasMessageContaining("isNewUser is required");
    }

    @Test
    void undeclaredFieldFails() {
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("AuthTokensResponse", SESSION.formatted(",\"email\":\"x\"")))
                .hasMessageContaining("email is not declared");
    }

    @Test
    void wrongTypeEnumPatternAndFormatFail() {
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("AuthTokensResponse",
                SESSION.formatted("").replace("900", "\"900\""))).hasMessageContaining("is not an integer");
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("AuthTokensResponse",
                SESSION.formatted("").replace("Bearer", "bearer"))).hasMessageContaining("is not in");
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("LegalVersions",
                "{\"termsVersion\":\"v1\",\"privacyPolicyVersion\":\"2026-12-01\"}")).hasMessageContaining("does not match");
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("OtpChallengeResponse",
                "{\"challengeId\":\"nope\",\"expiresInSeconds\":600,\"resendAvailableInSeconds\":60}"))
                .hasMessageContaining("is not a uuid");
    }

    @Test
    void nullForNonNullableFieldFails() {
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("AuthTokensResponse",
                SESSION.formatted("").replace("\"a\"", "null"))).hasMessageContaining("is null but not nullable");
    }

    @Test
    void scalarWrappedInAllOfIsCheckedAgainstItsParts() {
        String day = "{\"days\":[{\"weekday\":1,\"isWorking\":true,\"start\":%s,\"end\":\"19:00\",\"breaks\":[]}]}";
        assertThatCode(() -> {
            SpecSchemaContract.assertConforms("WorkingHours", day.formatted("\"10:00\""));
            SpecSchemaContract.assertConforms("WorkingHours", day.formatted("null"));
        }).doesNotThrowAnyException();
        assertThatThrownBy(() -> SpecSchemaContract.assertConforms("WorkingHours", day.formatted("\"25:00\"")))
                .hasMessageContaining("does not match");
    }
}
