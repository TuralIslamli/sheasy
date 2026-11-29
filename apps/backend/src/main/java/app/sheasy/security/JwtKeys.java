package app.sheasy.security;

import app.sheasy.config.SheasyProperties;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.RSAPrivateCrtKey;
import java.security.interfaces.RSAPrivateKey;
import java.security.interfaces.RSAPublicKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.X509EncodedKeySpec;
import java.util.Base64;
import org.springframework.stereotype.Component;

/**
 * RS256 key pair from {@code JWT_PRIVATE_KEY} (PKCS#8 PEM) and {@code JWT_PUBLIC_KEY} (X.509 PEM), {@code kid} from
 * {@code JWT_KID}. Only when both keys are empty and {@code sheasy.jwt.generate-ephemeral-keys=true}
 * (set in dev/test profiles only) a random 2048-bit pair is generated in memory.
 */
@Component
public class JwtKeys {

    private static final int MIN_RSA_BITS = 2048;

    private final RSAPrivateKey privateKey;
    private final RSAPublicKey publicKey;
    private final String kid;

    public JwtKeys(SheasyProperties properties) {
        SheasyProperties.Jwt jwt = properties.jwt();
        this.kid = jwt.kid();
        try {
            if (isBlank(jwt.privateKey()) && isBlank(jwt.publicKey()) && jwt.generateEphemeralKeys()) {
                KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
                generator.initialize(MIN_RSA_BITS);
                KeyPair pair = generator.generateKeyPair();
                this.privateKey = (RSAPrivateKey) pair.getPrivate();
                this.publicKey = (RSAPublicKey) pair.getPublic();
            } else {
                KeyFactory factory = KeyFactory.getInstance("RSA");
                this.privateKey = (RSAPrivateKey) factory.generatePrivate(new PKCS8EncodedKeySpec(pemBody(jwt.privateKey(), "JWT_PRIVATE_KEY")));
                this.publicKey = (RSAPublicKey) factory.generatePublic(new X509EncodedKeySpec(pemBody(jwt.publicKey(), "JWT_PUBLIC_KEY")));
            }
        } catch (GeneralSecurityException | IllegalArgumentException e) {
            // No cause and no key material in the message.
            throw new IllegalStateException("JWT_PRIVATE_KEY / JWT_PUBLIC_KEY are not valid RSA PEM keys");
        }
        if (publicKey.getModulus().bitLength() < MIN_RSA_BITS) {
            throw new IllegalStateException("JWT RSA key must be at least " + MIN_RSA_BITS + " bits");
        }
        if (privateKey instanceof RSAPrivateCrtKey crt && !crt.getModulus().equals(publicKey.getModulus())) {
            throw new IllegalStateException("JWT_PRIVATE_KEY and JWT_PUBLIC_KEY are not a key pair");
        }
    }

    private static byte[] pemBody(String pem, String name) {
        if (isBlank(pem)) {
            throw new IllegalArgumentException(name + " is empty");
        }
        String body = pem.replace("\\n", "\n")
                .replaceAll("-----BEGIN [A-Z ]+-----", "")
                .replaceAll("-----END [A-Z ]+-----", "")
                .replaceAll("\\s", "");
        return Base64.getDecoder().decode(body);
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    RSAPrivateKey privateKey() {
        return privateKey;
    }

    public RSAPublicKey publicKey() {
        return publicKey;
    }

    public String kid() {
        return kid;
    }
}
