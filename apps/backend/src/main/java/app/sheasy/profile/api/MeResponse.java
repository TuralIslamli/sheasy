package app.sheasy.profile.api;

import app.sheasy.auth.AppLocale;
import app.sheasy.profile.MeView;
import app.sheasy.profile.SignInMethod;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

/**
 * {@code MeResponse} of specs/api.openapi.yaml 0.6.0. No {@code phoneNumber} (D-56); {@code subscriptionTier} is always
 * {@code free} (D-25, D-45).
 */
public record MeResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) UUID id,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, maxLength = 254) String email,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) boolean emailIsPrivateRelay,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<SignInMethod> signInMethods,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) AppLocale locale,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED, allowableValues = {"free"}) String subscriptionTier,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) Instant createdAt,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) MasterProfile profile,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) BookingReadiness bookingReadiness) {

    static MeResponse of(MeView view, String webDomain) {
        MeView.Account account = view.account();
        return new MeResponse(account.id(), account.email(), account.emailIsPrivateRelay(), view.signInMethods(),
                account.locale(), view.business().subscriptionTier(), account.createdAt(),
                MasterProfile.of(view.business(), view.onlineBookingCount(), webDomain), BookingReadiness.of(view.missing()));
    }

    /** The response carries the account email: it must not end up in a log line through {@code toString()}. */
    @Override
    public String toString() {
        return "MeResponse[***]";
    }
}
