package app.sheasy.common.error;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.Map;

/** {@code ErrorResponse} of specs/api.openapi.yaml: {code, message, details?, traceId}. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ErrorResponse(String code, String message, Map<String, Object> details, String traceId) {
}
