package app.sheasy.common.crypto;

import app.sheasy.config.SheasyProperties;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.HexFormat;
import java.util.Locale;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.stereotype.Component;

/**
 * HMAC-SHA256 pseudonyms with {@code HMAC_SECRET} (64 lower-case hex chars) for IPs, device ids and phones
 * used in logs, Redis keys and limit tables (data-models §8, §10). Not reversible without the secret.
 */
@Component
public class PiiHasher {

    private static final String ALGORITHM = "HmacSHA256";

    private final SecretKeySpec key;

    public PiiHasher(SheasyProperties properties) {
        this.key = new SecretKeySpec(properties.hmacSecret().getBytes(StandardCharsets.UTF_8), ALGORITHM);
    }

    /** {@code email_change_log} hashes: the same normalization (trim, lower case) on write and on search (SUP-T1). */
    public String hashEmail(String email) {
        return email == null ? null : hash(email.trim().toLowerCase(Locale.ROOT));
    }

    public String hash(String value) {
        if (value == null) {
            return null;
        }
        try {
            Mac mac = Mac.getInstance(ALGORITHM);
            mac.init(key);
            return HexFormat.of().formatHex(mac.doFinal(value.getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("HMAC-SHA256 unavailable", e);
        }
    }
}
