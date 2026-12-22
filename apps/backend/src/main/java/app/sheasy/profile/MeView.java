package app.sheasy.profile;

import app.sheasy.auth.AppLocale;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

/** Everything {@code MeResponse} is built from: the user, the caller's business and the computed readiness. */
/** {@code onlineBookingCount}: appointments with {@code source = online}, any status (BOOK-03, D-95). */
public record MeView(Account account, List<SignInMethod> signInMethods, Business business, List<MissingReadiness> missing,
                     long onlineBookingCount) {

    /** {@code users} columns of the response. */
    public record Account(UUID id, String email, boolean emailIsPrivateRelay, AppLocale locale, Instant createdAt) {

        /** Email is PII: never part of a log line through {@code toString()}. */
        @Override
        public String toString() {
            return "Account[***]";
        }
    }

    /** {@code businesses} columns of the response (data-models §3). */
    public record Business(String displayName, String contactPhone, List<Sector> sectors, String slug, boolean slugCustomized,
                           String timezone, boolean bookingEnabled, int bufferMinutes, String subscriptionTier,
                           Instant onboardingCompletedAt, String address, String addressVisibility) {

        /** Name, phone and address are PII: never part of a log line through {@code toString()}. */
        @Override
        public String toString() {
            return "Business[***]";
        }
    }
}
