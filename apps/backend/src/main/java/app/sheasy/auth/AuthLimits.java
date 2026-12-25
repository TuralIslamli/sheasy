package app.sheasy.auth;

import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;

/**
 * Auth limits from configuration (AUTH-01 rule 19a, F-04). Each key is an environment variable with a default in
 * application.yml; a value that is not an integer ≥ 1 fails startup with the name of the variable (never its value).
 * Service code reads limits only from here.
 */
@Component
public class AuthLimits {

    /** Environment variable → property in application.yml. */
    static final Map<String, String> KEYS = keys();

    private final Map<String, Integer> values = new LinkedHashMap<>();

    public AuthLimits(Environment environment) {
        KEYS.forEach((variable, property) -> values.put(variable, parse(variable, environment.getProperty(property))));
    }

    private static Map<String, String> keys() {
        Map<String, String> keys = new LinkedHashMap<>();
        keys.put("OTP_ADDR_HOURLY", "sheasy.auth-limits.otp-addr-hourly");
        keys.put("OTP_ADDR_DAILY", "sheasy.auth-limits.otp-addr-daily");
        keys.put("OTP_IP_HOURLY", "sheasy.auth-limits.otp-ip-hourly");
        keys.put("OTP_IP_DAILY", "sheasy.auth-limits.otp-ip-daily");
        keys.put("OTP_VERIFY_IP_HOURLY", "sheasy.auth-limits.otp-verify-ip-hourly");
        keys.put("OTP_USER_DAILY", "sheasy.auth-limits.otp-user-daily");
        keys.put("SOCIAL_IP_15MIN", "sheasy.auth-limits.social-ip-15min");
        keys.put("EMAIL_DAILY_CAP", "sheasy.email.daily-cap");
        return Map.copyOf(keys);
    }

    /** Also used by the booking limits ({@code BookingLimits}). */
    public static int parse(String variable, String raw) {
        int value;
        try {
            value = Integer.parseInt(raw == null ? "" : raw.trim());
        } catch (NumberFormatException e) {
            throw new IllegalStateException(variable + " must be an integer >= 1");
        }
        if (value < 1) {
            throw new IllegalStateException(variable + " must be an integer >= 1");
        }
        return value;
    }

    private int get(String variable) {
        return values.get(variable);
    }

    public int addrHourly() {
        return get("OTP_ADDR_HOURLY");
    }

    public int addrDaily() {
        return get("OTP_ADDR_DAILY");
    }

    public int ipHourly() {
        return get("OTP_IP_HOURLY");
    }

    public int ipDaily() {
        return get("OTP_IP_DAILY");
    }

    public int verifyIpHourly() {
        return get("OTP_VERIFY_IP_HOURLY");
    }

    /** Used by AUTH-03 and PROFILE-04. */
    public int userDaily() {
        return get("OTP_USER_DAILY");
    }

    /** Used by AUTH-02. */
    public int socialIp15Min() {
        return get("SOCIAL_IP_15MIN");
    }

    /** Configured {@code EMAIL_DAILY_CAP}; the effective cap may be overridden at runtime ({@link EmailDailyCap}). */
    public int emailDailyCap() {
        return get("EMAIL_DAILY_CAP");
    }
}
