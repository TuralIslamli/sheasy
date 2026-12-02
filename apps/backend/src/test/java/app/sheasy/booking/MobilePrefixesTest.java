package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import org.junit.jupiter.api.Test;

/** BOOKING-02 rule 3: {@code ALLOWED_MOBILE_PREFIXES} is configuration, checked at startup like the reserved slugs. */
class MobilePrefixesTest {

    @Test
    void defaultListAllowsMobileAndRejectsLandline() {
        MobilePrefixes prefixes = new MobilePrefixes(List.of("10", "50", "51", "55", "60", "70", "77", "99"));
        assertThat(prefixes.allows("+994501234567")).isTrue();
        assertThat(prefixes.allows("+994121234567")).isFalse();
    }

    @Test
    void addingAPrefixInConfigAllowsItWithoutCodeChange() {
        assertThat(new MobilePrefixes(List.of(" 12", "50 ")).allows("+994121234567")).isTrue();
    }

    @Test
    void emptyOrMalformedListFailsStartup() {
        for (List<String> bad : List.of(List.<String>of(), List.of("5"), List.of("50", "abc"), List.of("500"), List.of(""))) {
            assertThatThrownBy(() -> new MobilePrefixes(bad)).as(bad.toString()).isInstanceOf(IllegalStateException.class);
        }
    }
}
