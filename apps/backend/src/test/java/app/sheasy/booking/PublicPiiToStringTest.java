package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.profile.PublicProfile;
import app.sheasy.profile.Sector;
import java.util.List;
import org.junit.jupiter.api.Test;

/** The public profile carries the master name (PII): {@code toString()} never prints it. */
class PublicPiiToStringTest {

    @Test
    void publicProfileHidesTheName() {
        assertThat(new PublicProfile("aynur", "Aynur Nails", List.of(Sector.manicure), 0, true).toString())
                .doesNotContain("Aynur Nails");
    }
}
