package app.sheasy.entitlement;

/**
 * A feature or paid add-on decided by {@code business_entitlements} (data-models §12, release-1 §6.18 rule 6).
 * R1 gates nothing (D-45), so production code defines no feature yet. A future feature is a constant of an enum that
 * implements this interface, e.g. {@code ANALYTICS_FINANCE("analytics.finance", false, null)}.
 */
public interface Feature {

    /** {@code business_entitlements.feature_key}, matches {@code ^[a-z][a-z0-9_.]{2,63}$}. */
    String key();

    /** Used when the business has no valid row for the feature. */
    boolean defaultEnabled();

    /** Used when the business has no valid row for the feature; {@code null} = not countable. */
    Integer defaultLimit();
}
