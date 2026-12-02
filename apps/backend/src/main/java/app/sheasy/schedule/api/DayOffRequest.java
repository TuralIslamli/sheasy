package app.sheasy.schedule.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.common.error.ApiException;
import app.sheasy.schedule.DayOffChanges;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.HashSet;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * Body of {@code POST} and {@code PATCH /v1/me/days-off} (PROFILE-05 rules 2, 3, 6). Properties are read as raw JSON
 * values and checked here, so {@code null} and values of the wrong JSON type are {@code 400 VALIDATION_ERROR} (Jackson
 * would read {@code 20261220} as an epoch day or coerce a number to a string); the setters record which properties were sent.
 */
abstract class DayOffRequest {

    private static final Pattern WHITESPACE = Pattern.compile("\\s+", Pattern.UNICODE_CHARACTER_CLASS);

    private final Set<String> present = new HashSet<>();
    private Object startDate;
    private Object endDate;
    private Object label;

    @Schema(type = "string", format = "date", description = "Local date `YYYY-MM-DD` (Asia/Baku).", example = "2026-12-20")
    public Object getStartDate() {
        return startDate;
    }

    public void setStartDate(Object startDate) {
        this.startDate = startDate;
        present.add("startDate");
    }

    @Schema(type = "string", format = "date", description = "Local date `YYYY-MM-DD` (Asia/Baku), inclusive.", example = "2027-01-05")
    public Object getEndDate() {
        return endDate;
    }

    public void setEndDate(Object endDate) {
        this.endDate = endDate;
        present.add("endDate");
    }

    @Schema(type = "string", nullable = true, maxLength = 60, description = "Trimmed; empty → null.")
    public Object getLabel() {
        return label;
    }

    public void setLabel(Object label) {
        this.label = label;
        present.add("label");
    }

    /**
     * @param create {@code true}: both dates are required; {@code false}: at least one property, only the sent ones checked
     * @throws ApiException {@code 400 VALIDATION_ERROR} with one {@code details.fields} entry per invalid property
     */
    DayOffChanges toChanges(boolean create) {
        FieldErrors errors = new FieldErrors();
        if (!create && present.isEmpty()) {
            throw errors.toException();
        }
        LocalDate start = create || present.contains("startDate") ? date(errors, "startDate", startDate) : null;
        LocalDate end = create || present.contains("endDate") ? date(errors, "endDate", endDate) : null;
        String validLabel = label(errors);
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        return new DayOffChanges(start, end, present.contains("label"), validLabel);
    }

    private static LocalDate date(FieldErrors errors, String field, Object value) {
        if (value == null) {
            errors.add(field, "required");
            return null;
        }
        try {
            // ISO_LOCAL_DATE is strict: 2026-13-01 and 2026-02-30 are rejected.
            return LocalDate.parse((String) value);
        } catch (ClassCastException | DateTimeParseException e) {
            errors.add(field, "format");
            return null;
        }
    }

    /** Collapse whitespace first, then strip: NBSP is whitespace for the regex but not for {@code strip()}. */
    private String label(FieldErrors errors) {
        if (label == null) {
            return null;
        }
        if (!(label instanceof String text)) {
            errors.add("label", "format");
            return null;
        }
        String normalized = WHITESPACE.matcher(text).replaceAll(" ").strip();
        if (normalized.codePointCount(0, normalized.length()) > 60) {
            errors.add("label", "too_long");
            return null;
        }
        return normalized.isEmpty() ? null : normalized;
    }

    /** The label is never logged (PROFILE-05 rule 3). */
    @Override
    public String toString() {
        return getClass().getSimpleName() + "[***]";
    }
}
