package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.common.web.ClientIpResolver;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

class ClientIpResolverTest {

    private static final List<String> CLOUDFLARE = List.of("173.245.48.0/20", "2400:cb00::/32");

    @Test
    void oneHopTakesLastEntryAndIgnoresSpoofedFirst() {
        assertThat(resolver(1).resolve(request("10.0.0.1", "1.2.3.4, 5.6.7.8"))).isEqualTo("5.6.7.8");
    }

    @Test
    void twoHopsTakeSecondFromTheEnd() {
        assertThat(resolver(2).resolve(request("10.0.0.1", "1.2.3.4, 5.6.7.8"))).isEqualTo("1.2.3.4");
    }

    @Test
    void zeroHopsUseSocketAddress() {
        assertThat(resolver(0).resolve(request("10.0.0.1", "1.2.3.4"))).isEqualTo("10.0.0.1");
    }

    @Test
    void fewerEntriesThanHopsUseSocketAddress() {
        assertThat(resolver(3).resolve(request("10.0.0.1", "1.2.3.4, 5.6.7.8"))).isEqualTo("10.0.0.1");
        assertThat(resolver(1).resolve(request("10.0.0.1", null))).isEqualTo("10.0.0.1");
    }

    @Test
    void multipleForwardedForHeadersAreConcatenatedInOrder() {
        MockHttpServletRequest request = request("10.0.0.1", "1.2.3.4");
        request.addHeader("X-Forwarded-For", "5.6.7.8");
        assertThat(resolver(1).resolve(request)).isEqualTo("5.6.7.8");
    }

    @Test
    void nonIpEntryFallsBackToSocketAddress() {
        assertThat(resolver(1).resolve(request("10.0.0.1", "1.2.3.4, evil.example"))).isEqualTo("10.0.0.1");
        assertThat(resolver(1).resolve(request("10.0.0.1", "1.2.3.4:443"))).isEqualTo("10.0.0.1");
    }

    @Test
    void ipv6EntryIsAccepted() {
        assertThat(resolver(1).resolve(request("10.0.0.1", "2001:db8::1"))).isEqualTo("2001:db8::1");
    }

    @Test
    void cloudflareHeaderIgnoredWhenHopIsOutsideRanges() {
        MockHttpServletRequest request = request("10.0.0.1", "1.2.3.4, 9.9.9.9");
        request.addHeader("CF-Connecting-IP", "6.6.6.6");
        assertThat(new ClientIpResolver(1, true, CLOUDFLARE).resolve(request)).isEqualTo("9.9.9.9");
    }

    @Test
    void cloudflareHeaderUsedWhenHopIsInsideRanges() {
        MockHttpServletRequest request = request("10.0.0.1", "1.2.3.4, 173.245.48.10");
        request.addHeader("CF-Connecting-IP", "6.6.6.6");
        assertThat(new ClientIpResolver(1, true, CLOUDFLARE).resolve(request)).isEqualTo("6.6.6.6");
    }

    @Test
    void cloudflareHeaderIgnoredWhenModeIsOff() {
        MockHttpServletRequest request = request("173.245.48.10", null);
        request.addHeader("CF-Connecting-IP", "6.6.6.6");
        assertThat(new ClientIpResolver(0, false, List.of()).resolve(request)).isEqualTo("173.245.48.10");
    }

    @Test
    void invalidCloudflareHeaderIsIgnored() {
        MockHttpServletRequest request = request("173.245.48.10", null);
        request.addHeader("CF-Connecting-IP", "localhost");
        assertThat(new ClientIpResolver(0, true, CLOUDFLARE).resolve(request)).isEqualTo("173.245.48.10");
    }

    @Test
    void cloudflareModeRequiresRanges() {
        assertThatThrownBy(() -> new ClientIpResolver(1, true, List.of()))
                .hasMessageContaining("CLOUDFLARE_IP_RANGES");
    }

    private static ClientIpResolver resolver(int hops) {
        return new ClientIpResolver(hops, false, List.of());
    }

    private static MockHttpServletRequest request(String remoteAddr, String forwardedFor) {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/v1/public/masters/x");
        request.setRemoteAddr(remoteAddr);
        if (forwardedFor != null) {
            request.addHeader("X-Forwarded-For", forwardedFor);
        }
        return request;
    }
}
