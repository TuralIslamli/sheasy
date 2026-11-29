package app.sheasy.common.logging;

import java.util.regex.Pattern;

/**
 * Masking for logs (release-1 §6.1 rule 5): phone {@code +994501234567} → {@code +99450***4567}
 * (first 6 and last 4 characters kept). The JSON log encoder applies the same rule to every logged string
 * as a safety net (logback-spring.xml); callers still mask explicitly.
 */
public final class PiiMasker {

    private static final Pattern E164_AZ = Pattern.compile("^\\+994[0-9]{9}$");
    private static final String FULL_MASK = "***";

    private PiiMasker() {
    }

    public static String maskPhone(String phone) {
        if (phone == null) {
            return null;
        }
        if (!E164_AZ.matcher(phone).matches()) {
            // Unknown format: do not risk leaking digits.
            return FULL_MASK;
        }
        return phone.substring(0, 6) + FULL_MASK + phone.substring(phone.length() - 4);
    }
}
