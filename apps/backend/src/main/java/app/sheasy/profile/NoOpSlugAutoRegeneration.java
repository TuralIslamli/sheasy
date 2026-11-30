package app.sheasy.profile;

import java.util.UUID;
import org.springframework.stereotype.Component;

/** Placeholder until PROFILE-02 is implemented: the slug is not regenerated. PROFILE-02 deletes this class. */
@Component
class NoOpSlugAutoRegeneration implements SlugAutoRegeneration {

    @Override
    public void regenerateFromName(UUID businessId, String displayName) {
        // Intentionally empty: see SlugAutoRegeneration.
    }
}
