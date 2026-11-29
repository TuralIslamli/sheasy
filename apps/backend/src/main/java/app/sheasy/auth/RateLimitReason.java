package app.sheasy.auth;

/** {@code reason} label of {@code auth_rate_limited_total} (AUTH-01 rule 19b). */
public enum RateLimitReason {
    RESEND_TOO_EARLY, ADDR_HOURLY, ADDR_DAILY, USER_DAILY, ATTEMPTS_LOCKED, IP_HOURLY, IP_DAILY, VERIFY_IP, GLOBAL_CAP,
    SOCIAL_IP, LOGOUT_ALL;

    public String label() {
        return name().toLowerCase(java.util.Locale.ROOT);
    }
}
