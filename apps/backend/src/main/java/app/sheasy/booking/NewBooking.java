package app.sheasy.booking;

import app.sheasy.auth.AppLocale;
import java.time.Instant;
import java.util.UUID;

/** Validated {@code CreatePublicBookingRequest}: the name is normalized, the phone allowed, consent given. */
public record NewBooking(UUID serviceId, Instant startsAt, String clientName, String clientPhone, AppLocale locale,
                         String website, String captchaToken) {

    /** Name, phone and captcha token are never printed (SECURITY.md). */
    @Override
    public String toString() {
        return "NewBooking[***]";
    }
}
