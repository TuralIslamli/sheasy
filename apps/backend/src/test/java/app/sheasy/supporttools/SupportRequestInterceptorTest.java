package app.sheasy.supporttools;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.common.web.RequestLoggingFilter;
import app.sheasy.supporttools.probe.SubpackageProbe;
import org.junit.jupiter.api.Test;

/** Docker-free: which handlers the interceptor guards (Leyla #177: subpackages too, no sibling packages). */
class SupportRequestInterceptorTest {

    @Test
    void ownPackageAndSubpackagesAreSupportHandlers() {
        assertThat(SupportRequestInterceptor.isSupportHandler(RevokeSessionsController.class)).isTrue();
        assertThat(SupportRequestInterceptor.isSupportHandler(SubpackageProbe.class)).isTrue();
    }

    @Test
    void otherPackagesAreNot() {
        assertThat(SupportRequestInterceptor.isSupportHandler(RequestLoggingFilter.class)).isFalse();
        assertThat(SupportRequestInterceptor.isSupportHandler(Object.class)).isFalse();
        assertThat(SupportRequestInterceptor.isSupportHandler(app.sheasy.supporttoolsx.SiblingProbe.class)).isFalse();
    }
}
