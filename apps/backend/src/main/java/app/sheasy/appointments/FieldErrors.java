package app.sheasy.appointments;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;

/** Collects {@code {field, code}} entries of a {@code 400 VALIDATION_ERROR} (codes: required, too_short, too_long, pattern, min, max, enum, format, range_too_large). */
public final class FieldErrors {

    private final List<Map<String, String>> fields = new ArrayList<>();

    public static ApiException invalid(String field, String code) {
        FieldErrors errors = new FieldErrors();
        errors.add(field, code);
        return errors.toException();
    }

    public void add(String field, String code) {
        Map<String, String> entry = new LinkedHashMap<>();
        entry.put("field", field);
        entry.put("code", code);
        fields.add(entry);
    }

    public boolean isEmpty() {
        return fields.isEmpty();
    }

    /** No entries (an empty body) gives a plain {@code 400} without {@code details}. */
    public ApiException toException() {
        Map<String, Object> details = fields.isEmpty() ? null : Map.of("fields", List.copyOf(fields));
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid", details);
    }
}
