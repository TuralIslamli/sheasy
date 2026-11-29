package app.sheasy.entitlement;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.IntegrationTest;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/** PROFILE-06 AC: a valid {@code business_entitlements} row overrides the feature default; otherwise the default applies. */
class EntitlementServiceTest extends IntegrationTest {

    /** Test-only features: R1 production code defines none (D-45). */
    enum TestFeature implements Feature {
        OFF_BY_DEFAULT("test.off_by_default", false, null),
        SEATS("test.seats", true, 1);

        private final String key;
        private final boolean defaultEnabled;
        private final Integer defaultLimit;

        TestFeature(String key, boolean defaultEnabled, Integer defaultLimit) {
            this.key = key;
            this.defaultEnabled = defaultEnabled;
            this.defaultLimit = defaultLimit;
        }

        @Override
        public String key() {
            return key;
        }

        @Override
        public boolean defaultEnabled() {
            return defaultEnabled;
        }

        @Override
        public Integer defaultLimit() {
            return defaultLimit;
        }
    }

    @Autowired
    EntitlementService entitlements;

    @Test
    void withoutRowTheDefaultApplies() {
        UUID business = createBusiness(createUser());
        assertThat(entitlements.isEnabled(business, TestFeature.OFF_BY_DEFAULT)).isFalse();
        assertThat(entitlements.isEnabled(business, TestFeature.SEATS)).isTrue();
        assertThat(entitlements.limit(business, TestFeature.OFF_BY_DEFAULT)).isNull();
        assertThat(entitlements.limit(business, TestFeature.SEATS)).isEqualTo(1);
    }

    @Test
    void validRowOverridesTheDefault() {
        UUID business = createBusiness(createUser());
        grant(business, TestFeature.OFF_BY_DEFAULT, true, null, "now() - interval '1 minute'", "NULL");
        grant(business, TestFeature.SEATS, false, 5, "now() - interval '1 minute'", "now() + interval '1 day'");

        assertThat(entitlements.isEnabled(business, TestFeature.OFF_BY_DEFAULT)).isTrue();
        assertThat(entitlements.isEnabled(business, TestFeature.SEATS)).isFalse();
        assertThat(entitlements.limit(business, TestFeature.SEATS)).isEqualTo(5);
    }

    @Test
    void expiredOrNotYetValidRowFallsBackToTheDefault() {
        UUID business = createBusiness(createUser());
        grant(business, TestFeature.OFF_BY_DEFAULT, true, null, "now() - interval '2 days'", "now() - interval '1 day'");
        grant(business, TestFeature.SEATS, false, 5, "now() + interval '1 day'", "NULL");

        assertThat(entitlements.isEnabled(business, TestFeature.OFF_BY_DEFAULT)).isFalse();
        assertThat(entitlements.isEnabled(business, TestFeature.SEATS)).isTrue();
        assertThat(entitlements.limit(business, TestFeature.SEATS)).isEqualTo(1);
    }

    @Test
    void rowOfAnotherBusinessDoesNotApply() {
        UUID business = createBusiness(createUser());
        UUID other = createBusiness(createUser());
        grant(other, TestFeature.OFF_BY_DEFAULT, true, null, "now() - interval '1 minute'", "NULL");

        assertThat(entitlements.isEnabled(business, TestFeature.OFF_BY_DEFAULT)).isFalse();
    }

    /**
     * data-models §12: {@code limit_value = NULL} means «not countable». A valid row with NULL overrides the default limit
     * of a countable feature: {@code limit()} returns {@code null}, not the default (QA PROFILE-06 backlog п.2).
     */
    @Test
    void validRowWithNullLimitMeansNotCountable() {
        UUID business = createBusiness(createUser());
        grant(business, TestFeature.SEATS, true, null, "now() - interval '1 minute'", "NULL");

        assertThat(entitlements.limit(business, TestFeature.SEATS)).isNull();
        assertThat(entitlements.isEnabled(business, TestFeature.SEATS)).isTrue();
    }

    private void grant(UUID business, Feature feature, boolean enabled, Integer limit, String validFromSql, String validUntilSql) {
        jdbc.update("INSERT INTO business_entitlements (business_id, feature_key, enabled, limit_value, source, valid_from, valid_until) "
                + "VALUES (?, ?, ?, ?, 'grant', " + validFromSql + ", " + validUntilSql + ")", business, feature.key(), enabled, limit);
    }
}
