package app.sheasy.appointments.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.common.text.PersonName;
import io.swagger.v3.oas.annotations.media.Schema;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.temporal.ChronoUnit;
import java.util.HashSet;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * Properties shared by {@code CreateAppointmentRequest} and {@code UpdateAppointmentRequest} and the value rules 3 and 4
 * of APPT-01. The setters record which properties were sent (the update treats «sent as null» differently from «not
 * sent»). Wrong JSON types and malformed bodies are rejected by Jackson ({@code 400 VALIDATION_ERROR}).
 */
abstract class AppointmentRequest {

    static final String MONEY = "^\\d{1,5}(\\.\\d{1,2})?$";
    private static final Pattern PRICE = Pattern.compile(MONEY);
    private static final BigDecimal MAX_PRICE = new BigDecimal("10000");
    private static final long DAYS_RANGE = 365;

    final Set<String> present = new HashSet<>();
    private UUID clientId;
    private String serviceName;
    private Integer durationMinutes;
    private String priceAmount;
    private OffsetDateTime startsAt;
    private Boolean allowOverlap;

    public UUID getClientId() {
        return clientId;
    }

    public void setClientId(UUID clientId) {
        this.clientId = clientId;
        present.add("clientId");
    }

    @Schema(minLength = 1, maxLength = 60, description = "Trimmed, inner whitespace collapsed.")
    public String getServiceName() {
        return serviceName;
    }

    public void setServiceName(String serviceName) {
        this.serviceName = serviceName;
        present.add("serviceName");
    }

    @Schema(minimum = "5", maximum = "720", multipleOf = 5)
    public Integer getDurationMinutes() {
        return durationMinutes;
    }

    public void setDurationMinutes(Integer durationMinutes) {
        this.durationMinutes = durationMinutes;
        present.add("durationMinutes");
    }

    @Schema(pattern = MONEY, example = "30.00", description = "Decimal amount in AZN, 0.00–10000.00.")
    public String getPriceAmount() {
        return priceAmount;
    }

    public void setPriceAmount(String priceAmount) {
        this.priceAmount = priceAmount;
        present.add("priceAmount");
    }

    @Schema(description = "On a 5-minute boundary; within now ± 365 days.")
    public OffsetDateTime getStartsAt() {
        return startsAt;
    }

    public void setStartsAt(OffsetDateTime startsAt) {
        this.startsAt = startsAt;
        present.add("startsAt");
    }

    @Schema(defaultValue = "false")
    public Boolean getAllowOverlap() {
        return allowOverlap;
    }

    public void setAllowOverlap(Boolean allowOverlap) {
        this.allowOverlap = allowOverlap;
        present.add("allowOverlap");
    }

    boolean overlapAllowed() {
        return Boolean.TRUE.equals(allowOverlap);
    }

    /** Collapse whitespace first, then strip (NBSP is whitespace for the regex but not for {@code strip()}); 1–60 characters. */
    String validServiceName(FieldErrors errors, boolean sentAsNullIsError) {
        if (serviceName == null) {
            required(errors, "serviceName", sentAsNullIsError);
            return null;
        }
        String normalized = PersonName.normalize(serviceName);
        int length = normalized.codePointCount(0, normalized.length());
        if (length < 1 || length > 60) {
            errors.add("serviceName", length < 1 ? "too_short" : "too_long");
            return null;
        }
        return normalized;
    }

    Integer validDuration(FieldErrors errors, boolean sentAsNullIsError) {
        if (durationMinutes == null) {
            required(errors, "durationMinutes", sentAsNullIsError);
            return null;
        }
        if (durationMinutes < 5 || durationMinutes > 720 || durationMinutes % 5 != 0) {
            errors.add("durationMinutes", durationMinutes < 5 ? "min" : durationMinutes > 720 ? "max" : "format");
            return null;
        }
        return durationMinutes;
    }

    BigDecimal validPrice(FieldErrors errors, boolean sentAsNullIsError) {
        if (priceAmount == null) {
            required(errors, "priceAmount", sentAsNullIsError);
            return null;
        }
        return money(priceAmount, errors);
    }

    /** Rule 4: {@link #MONEY}, at most 10000; scale 2. {@code null} after adding the {@code priceAmount} error. */
    static BigDecimal money(String priceAmount, FieldErrors errors) {
        if (!PRICE.matcher(priceAmount).matches()) {
            errors.add("priceAmount", "pattern");
            return null;
        }
        BigDecimal price = new BigDecimal(priceAmount);
        if (price.compareTo(MAX_PRICE) > 0) {
            errors.add("priceAmount", "max");
            return null;
        }
        return price.setScale(2);
    }

    /** 5-minute boundary with zero seconds (else {@code format}), within {@code now ± 365 days} (else {@code min} / {@code max}). */
    Instant validStartsAt(FieldErrors errors, boolean sentAsNullIsError, Instant now) {
        if (startsAt == null) {
            required(errors, "startsAt", sentAsNullIsError);
            return null;
        }
        Instant instant = startsAt.toInstant();
        if (instant.getNano() != 0 || instant.getEpochSecond() % 300 != 0) {
            errors.add("startsAt", "format");
            return null;
        }
        if (instant.isBefore(now.minus(DAYS_RANGE, ChronoUnit.DAYS)) || instant.isAfter(now.plus(DAYS_RANGE, ChronoUnit.DAYS))) {
            errors.add("startsAt", instant.isBefore(now) ? "min" : "max");
            return null;
        }
        return instant;
    }

    /** Codepoints, not UTF-16 units: the column limit is characters. */
    static boolean notesTooLong(String notes) {
        return notes != null && notes.codePointCount(0, notes.length()) > 500;
    }

    private void required(FieldErrors errors, String field, boolean sentAsNullIsError) {
        if (sentAsNullIsError && present.contains(field)) {
            errors.add(field, "required");
        }
    }
}
