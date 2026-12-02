package app.sheasy.booking;

import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.ratelimit.RateLimitExceededException;

/**
 * The one public answer for L1–L5 and L7 (BOOKING-02 rule 11): {@code 429 BOOKING_LIMIT_REACHED}, no details,
 * {@code Retry-After: 3600}. {@link #limit()} goes only to the log and the metric.
 */
class BookingLimitReached extends RateLimitExceededException {

    static final long RETRY_AFTER_SECONDS = 3600;

    private final String limit;

    BookingLimitReached(String limit) {
        super(ErrorCode.BOOKING_LIMIT_REACHED, "Booking limit reached", RETRY_AFTER_SECONDS, null);
        this.limit = limit;
    }

    String limit() {
        return limit;
    }
}
