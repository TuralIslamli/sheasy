package app.sheasy.support;

import java.security.KeyPairGenerator;
import java.security.PrivateKey;
import java.util.Base64;

/** A Firebase service account JSON key of a made-up project, with a freshly generated RSA key (never a real one). */
public final class TestFcmCredentials {

    public static final String PROJECT_ID = "sheasy-test";

    private TestFcmCredentials() {
    }

    public static String json() {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
            generator.initialize(2048);
            return json(generator.generateKeyPair().getPrivate());
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    public static String json(PrivateKey key) {
        String pem = "-----BEGIN PRIVATE KEY-----\\n" + Base64.getEncoder().encodeToString(key.getEncoded()) + "\\n-----END PRIVATE KEY-----\\n";
        return "{\"type\":\"service_account\",\"project_id\":\"" + PROJECT_ID + "\",\"private_key_id\":\"test\","
                + "\"private_key\":\"" + pem + "\",\"client_email\":\"push@" + PROJECT_ID + ".iam.gserviceaccount.com\","
                + "\"token_uri\":\"https://oauth2.googleapis.com/token\"}";
    }
}
