package app.sheasy.profile.api;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.AppLocale;
import app.sheasy.profile.MeView;
import app.sheasy.profile.MissingReadiness;
import app.sheasy.profile.ProfileChanges;
import app.sheasy.profile.Sector;
import app.sheasy.profile.SignInMethod;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** Leyla F-3 (PROFILE-01): objects that carry name, phone or email never print them through {@code toString()}. */
class ProfilePiiToStringTest {

    private static final String NAME = "Qzxnamemarker";
    private static final String PHONE = "+994557771234";
    private static final String PHONE_DIGITS = "557771234";
    private static final String EMAIL = "qzxmailmarker@example.test";

    private static final String ADDRESS = "Qzxaddressmarker 12";

    private static final MeView.Account ACCOUNT =
            new MeView.Account(UUID.randomUUID(), EMAIL, false, AppLocale.az, Instant.parse("2026-12-01T08:00:00Z"));
    private static final MeView.Business BUSINESS = new MeView.Business(NAME + " Əliyeva", PHONE, List.of(Sector.barber),
            "slug-x", false, "Asia/Baku", true, 0, "free", null,
            ADDRESS, "public");
    private static final MeView VIEW = new MeView(ACCOUNT, List.of(SignInMethod.email), BUSINESS,
            List.of(MissingReadiness.services), 0);

    private static void assertNoPii(Object value) {
        assertThat(value.toString()).doesNotContain(ADDRESS, NAME, PHONE, PHONE_DIGITS, EMAIL, "qzxmailmarker");
    }

    @Test
    void profileChanges() {
        assertNoPii(new ProfileChanges(true, NAME, true, PHONE, true, ADDRESS, "public", List.of(Sector.barber), true, 5, false));
    }

    @Test
    void meViewAccountAndBusiness() {
        assertNoPii(ACCOUNT);
        assertNoPii(BUSINESS);
    }

    @Test
    void meViewAsAWhole() {
        assertNoPii(VIEW);
    }

    @Test
    void masterProfileAndMeResponse() {
        MasterProfile profile = MasterProfile.of(BUSINESS, 0, "sheasy.az");
        assertThat(profile.displayName()).contains(NAME); // the marker really is inside the object
        assertNoPii(profile);
        MeResponse response = MeResponse.of(VIEW, "sheasy.az");
        assertThat(response.email()).isEqualTo(EMAIL);
        assertNoPii(response);
    }
}
