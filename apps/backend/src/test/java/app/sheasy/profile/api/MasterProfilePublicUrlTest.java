package app.sheasy.profile.api;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.profile.MeView;
import java.util.List;
import org.junit.jupiter.api.Test;

/** FB-07: a dev web host with a port (device testing over LAN) gets an http link; production stays https. */
class MasterProfilePublicUrlTest {

    private static final MeView.Business BUSINESS =
            new MeView.Business("Tural", "+994501234567", List.of(), "tural", false, "Asia/Baku", true, 0, "free", null, null, "after_booking");

    @Test
    void productionDomainIsHttps() {
        assertThat(MasterProfile.of(BUSINESS, 0, "sheasy.az").publicUrl()).isEqualTo("https://sheasy.az/tural");
    }

    @Test
    void lanHostWithPortIsHttp() {
        assertThat(MasterProfile.of(BUSINESS, 0, "172.20.10.3:3000").publicUrl()).isEqualTo("http://172.20.10.3:3000/tural");
    }
}
