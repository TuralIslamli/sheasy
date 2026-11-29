package app.sheasy.common.error;

import java.util.Map;
import org.springframework.http.HttpStatus;

/**
 * Business error with an HTTP status and a stable {@link ErrorCode}. {@code message} is technical English
 * and must not contain PII; {@code details} only what the spec defines for the code.
 */
public class ApiException extends RuntimeException {

    private final HttpStatus status;
    private final ErrorCode code;
    private final transient Map<String, Object> details;

    public ApiException(HttpStatus status, ErrorCode code, String message) {
        this(status, code, message, null);
    }

    public ApiException(HttpStatus status, ErrorCode code, String message, Map<String, Object> details) {
        super(message, null, false, false);
        this.status = status;
        this.code = code;
        this.details = details;
    }

    public HttpStatus status() {
        return status;
    }

    public ErrorCode code() {
        return code;
    }

    public Map<String, Object> details() {
        return details;
    }
}
