package app.sheasy.security;

import java.util.UUID;

/** Principal of an authenticated request; controllers get it with {@code @AuthenticationPrincipal}. */
public record AuthenticatedUser(UUID userId) {
}
