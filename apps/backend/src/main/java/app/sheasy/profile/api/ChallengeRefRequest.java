package app.sheasy.profile.api;

import jakarta.validation.constraints.NotNull;
import java.util.UUID;

/** {@code ChallengeRefRequest}. */
public record ChallengeRefRequest(@NotNull UUID challengeId) {
}
