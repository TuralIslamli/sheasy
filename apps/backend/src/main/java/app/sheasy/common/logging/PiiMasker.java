package app.sheasy.common.logging;

import java.util.regex.Pattern;

/**
 * Masking for logs: phone {@code +994501234567} → {@code +99450***4567} (release-1 §6.1 rule 5, first 6 and last 4
 * characters kept); email {@code aynur@gmail.com} → {@code a***@gmail.com} (data-models conventions, first character of
 * the local part + {@code ***} + {@code @} + domain). The JSON log encoder applies the same rules to every logged string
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

    public static String maskEmail(String email) {
        if (email == null) {
            return null;
        }
        int at = email.lastIndexOf('@');
        if (at < 1 || at == email.length() - 1) {
            // Not an address: do not risk leaking it.
            return FULL_MASK;
        }
        return email.charAt(0) + FULL_MASK + email.substring(at);
    }
}
