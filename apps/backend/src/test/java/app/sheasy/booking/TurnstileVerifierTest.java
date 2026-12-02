package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.net.URI;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;

/** BOOKING-02 security AC: the Turnstile secret is required only when the captcha is on; when off nothing is called. */
class TurnstileVerifierTest {

    private static final URI UNREACHABLE = URI.create("http://127.0.0.1:9/siteverify");

    @Test
    void offStartsWithoutSecretAndAcceptsAnyToken() {
        TurnstileVerifier verifier = new TurnstileVerifier(false, "", UNREACHABLE, JsonMapper.builder().build());
        assertThatCode(() -> verifier.verify(null)).doesNotThrowAnyException();
        assertThatCode(() -> verifier.verify("anything")).doesNotThrowAnyException();
    }

    @Test
    void onWithoutSecretFailsStartup() {
        assertThatThrownBy(() -> new TurnstileVerifier(true, " ", UNREACHABLE, JsonMapper.builder().build()))
                .isInstanceOf(IllegalStateException.class).hasMessageContaining("TURNSTILE_SECRET_KEY");
    }

    @Test
    void unreachableSiteverifyFailsClosed() {
        TurnstileVerifier verifier = new TurnstileVerifier(true, "secret", UNREACHABLE, JsonMapper.builder().build());
        assertThatThrownBy(() -> verifier.verify("token")).hasMessage("Captcha is invalid");
    }
}
