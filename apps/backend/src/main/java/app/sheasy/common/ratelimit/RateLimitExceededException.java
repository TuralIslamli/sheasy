package app.sheasy.common.ratelimit;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.util.Map;
import org.springframework.http.HttpStatus;

/** {@code 429} with {@code Retry-After} (integer seconds, at least 1). */
public class RateLimitExceededException extends ApiException {

    private final long retryAfterSeconds;

    public RateLimitExceededException(ErrorCode code, long retryAfterSeconds) {
        this(code, retryAfterSeconds, null);
    }

    public RateLimitExceededException(ErrorCode code, long retryAfterSeconds, Map<String, Object> details) {
        this(code, "Too many requests", retryAfterSeconds, details);
    }

    public RateLimitExceededException(ErrorCode code, String message, long retryAfterSeconds, Map<String, Object> details) {
        super(HttpStatus.TOO_MANY_REQUESTS, code, message, details);
        this.retryAfterSeconds = Math.max(1, retryAfterSeconds);
    }

    public long retryAfterSeconds() {
        return retryAfterSeconds;
    }
}
