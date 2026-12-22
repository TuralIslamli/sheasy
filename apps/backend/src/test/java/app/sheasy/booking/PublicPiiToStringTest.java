package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.AppLocale;
import app.sheasy.booking.api.CreatePublicBookingRequest;
import app.sheasy.profile.PublicProfile;
import app.sheasy.profile.Sector;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** The public profile carries the master name (PII): {@code toString()} never prints it. */
class PublicPiiToStringTest {

    @Test
    void publicProfileHidesTheName() {
        assertThat(new PublicProfile("aynur", "Aynur Nails", List.of(Sector.manicure), 0, true, "+994557771234",
                "Nizami küç. 5", true).toString()).doesNotContain("Aynur Nails", "Nizami");
    }

    @Test
    void bookingTypesHideNamePhoneAndToken() {
        UUID id = UUID.randomUUID();
        Instant at = Instant.parse("2026-12-02T06:00:00Z");
        List<Object> values = List.of(
                new CreatePublicBookingRequest(id, OffsetDateTime.parse("2026-12-02T10:00:00+04:00"), "Zülfiyyə Marker",
                        "+994509137246", true, AppLocale.az, null, "token-marker"),
                new NewBooking(id, at, "Zülfiyyə Marker", "+994509137246", AppLocale.az, null, "token-marker"),
                new PublicBookingConfirmation(id, "confirmed", new PublicBookingConfirmation.Master("Aynur Nails", "+994557771234", "Nizami küç. 5"),
                        "Manikür", 60, "20.00", "AZN", at, at, LocalDate.parse("2026-12-02"), "10:00", "Zülfiyyə Marker"),
                new PublicBookingConfirmation.Master("Aynur Nails", "+994557771234", "Nizami küç. 5"));
        for (Object value : values) {
            assertThat(value.toString()).endsWith("[***]")
                    .doesNotContain("Zülfiyyə", "9137246", "token-marker", "Aynur", "7771234", "Nizami");
        }
    }
}
