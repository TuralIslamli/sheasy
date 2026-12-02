package app.sheasy.profile.api;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpStatus;

/** {@code 400 VALIDATION_ERROR} with {@code details.fields} for rules that Bean Validation cannot express. */
final class RequestErrors {

    private RequestErrors() {
    }

    /** Collects {@code {field, code}} entries (codes of specs/api.openapi.yaml: required, too_short, too_long, pattern, enum, format). */
    static final class Fields {

        private final List<Map<String, String>> fields = new ArrayList<>();

        void add(String field, String code) {
            Map<String, String> entry = new LinkedHashMap<>();
            entry.put("field", field);
            entry.put("code", code);
            fields.add(entry);
        }

        boolean isEmpty() {
            return fields.isEmpty();
        }

        ApiException toException() {
            Map<String, Object> details = fields.isEmpty() ? null : Map.of("fields", List.copyOf(fields));
            return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid", details);
        }
    }
}
