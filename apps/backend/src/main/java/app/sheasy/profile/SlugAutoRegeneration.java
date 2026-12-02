package app.sheasy.profile;

import java.util.UUID;

/**
 * Seam to PROFILE-02 (PROFILE-01 rule 7): called in the same transaction right after {@code displayName} was set to a
 * non-empty value, on every such update. The implementation regenerates the slug only if {@code slug_customized=false}
 * and the current slug is still the random one ({@code source = 'random'}); otherwise it does nothing. Implemented by
 * {@link SlugService} (PROFILE-02 rule 5). {@code displayName} is PII: never log it.
 */
public interface SlugAutoRegeneration {

    void regenerateFromName(UUID businessId, String displayName);
}
