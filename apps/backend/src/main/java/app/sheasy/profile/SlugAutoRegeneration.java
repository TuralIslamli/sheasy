package app.sheasy.profile;

import java.util.UUID;

/**
 * Seam to PROFILE-02 (PROFILE-01 rule 7): called in the same transaction right after {@code displayName} was set to a
 * non-empty value. PROFILE-02 implements the regeneration ({@code slug_customized=false}, random slug, transliteration,
 * reserved and taken checks) and replaces {@link NoOpSlugAutoRegeneration}. {@code displayName} is PII: never log it.
 */
public interface SlugAutoRegeneration {

    void regenerateFromName(UUID businessId, String displayName);
}
