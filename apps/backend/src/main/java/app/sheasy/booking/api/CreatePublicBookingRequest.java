package app.sheasy.booking.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.auth.AppLocale;
import app.sheasy.booking.MobilePrefixes;
import app.sheasy.booking.NewBooking;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.text.PersonName;
import io.swagger.v3.oas.annotations.media.Schema;
import java.text.Normalizer;
import java.time.OffsetDateTime;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;

/** {@code CreatePublicBookingRequest} (BOOKING-02 rules 2–5, release-1 §6.13). */
public record CreatePublicBookingRequest(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID serviceId,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, description = "Must equal one of the free slots returned by /slots.") OffsetDateTime startsAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, minLength = 2, maxLength = 60) String clientName,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, pattern = "^\\+994[0-9]{9}$", example = "+994501234567") String clientPhone,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Boolean consentAccepted,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) AppLocale locale,
        @Schema(maxLength = 200, description = "Honeypot. Hidden from users; must be empty or absent.") String website,
        @Schema(maxLength = 2048, description = "Cloudflare Turnstile response token. Never logged.") String captchaToken) {

    private static final Pattern PHONE = Pattern.compile("^\\+994[0-9]{9}$");
    // PO 22.12: the name reaches the master's push and the WhatsApp reminder: no links, addresses or phone numbers (D-140; NFKC: ＠, ｗｗｗ．, ７).
    // A phone is 7 or more digits with only spaces or dashes between them.
    // shortcut: a number split by dots, brackets or letters is not caught, widen the separators if this is abused
    private static final Pattern LINK_OR_PHONE = Pattern.compile("://|www\\.|@|\\p{Nd}(?:[\\s\\p{Pd}]*\\p{Nd}){6,}",
            Pattern.CASE_INSENSITIVE);

    /**
     * @throws ApiException {@code 400 VALIDATION_ERROR} (all invalid fields), then {@code 400 PHONE_NOT_ALLOWED}, then
     *         {@code 400 CONSENT_REQUIRED}
     */
    NewBooking validate(MobilePrefixes prefixes) {
        FieldErrors errors = new FieldErrors();
        if (serviceId == null) {
            errors.add("serviceId", "required");
        }
        if (startsAt == null) {
            errors.add("startsAt", "required");
        } else if (startsAt.getYear() < 2000 || startsAt.getYear() > 9999) {
            // RFC 3339 has 4-digit years; keeps date arithmetic away from Instant/LocalDate limits.
            errors.add("startsAt", "format");
        }
        String name = null;
        if (clientName == null) {
            errors.add("clientName", "required");
        } else {
            name = PersonName.normalize(clientName);
            String violation = PersonName.clientViolation(name);
            if (violation == null && LINK_OR_PHONE.matcher(Normalizer.normalize(name, Normalizer.Form.NFKC)).find()) {
                violation = "format";
            }
            if (violation != null) {
                errors.add("clientName", violation);
            }
        }
        if (clientPhone == null) {
            errors.add("clientPhone", "required");
        } else if (!PHONE.matcher(clientPhone).matches()) {
            errors.add("clientPhone", "pattern");
        }
        if (consentAccepted == null) {
            errors.add("consentAccepted", "required");
        }
        if (locale == null) {
            errors.add("locale", "required");
        }
        if (website != null && website.length() > 200) {
            errors.add("website", "too_long");
        }
        if (captchaToken != null && captchaToken.length() > 2048) {
            errors.add("captchaToken", "too_long");
        }
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        if (!prefixes.allows(clientPhone)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.PHONE_NOT_ALLOWED, "Phone number is not allowed");
        }
        if (!consentAccepted) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.CONSENT_REQUIRED, "Consent is required");
        }
        return new NewBooking(serviceId, startsAt.toInstant(), name, clientPhone, locale, website, captchaToken);
    }

    /** Name, phone and captcha token are never printed (SECURITY.md). */
    @Override
    public String toString() {
        return "CreatePublicBookingRequest[***]";
    }
}
