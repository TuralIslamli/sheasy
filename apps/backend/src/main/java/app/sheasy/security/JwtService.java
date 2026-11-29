package app.sheasy.security;

import app.sheasy.config.SheasyProperties;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.JwtParser;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.ProtectedHeader;
import io.jsonwebtoken.UnsupportedJwtException;
import java.security.Key;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;
import org.springframework.stereotype.Service;

/**
 * Access tokens (release-1 §6.4): JWT RS256, claims {@code sub, iat, exp, jti}, header {@code kid}.
 * Verification accepts RS256 only and only the configured {@code kid}.
 */
@Service
public class JwtService {

    static final String ALGORITHM = "RS256";

    private final JwtKeys keys;
    private final Duration accessTokenTtl;
    private final Clock clock;
    private final JwtParser parser;

    public JwtService(JwtKeys keys, SheasyProperties properties, Clock clock) {
        this.keys = keys;
        this.accessTokenTtl = properties.jwt().accessTokenTtl();
        this.clock = clock;
        this.parser = Jwts.parser()
                .keyLocator(this::locateKey)
                .clock(() -> Date.from(clock.instant()))
                .build();
    }

    /** Issues an access token for {@code userId} (used by AUTH-02). */
    public String issueAccessToken(UUID userId) {
        Instant now = clock.instant();
        return Jwts.builder()
                .header().keyId(keys.kid()).and()
                .subject(userId.toString())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(accessTokenTtl)))
                .id(UUID.randomUUID().toString())
                .signWith(keys.privateKey(), Jwts.SIG.RS256)
                .compact();
    }

    /**
     * Verifies signature, algorithm, {@code kid} and expiry.
     *
     * @throws JwtException or {@link IllegalArgumentException} for any invalid token
     */
    public VerifiedToken verify(String token) {
        Claims claims = parser.parseSignedClaims(token).getPayload();
        if (claims.getSubject() == null || claims.getIssuedAt() == null || claims.getExpiration() == null) {
            throw new UnsupportedJwtException("Required claims missing");
        }
        return new VerifiedToken(UUID.fromString(claims.getSubject()), claims.getIssuedAt().toInstant());
    }

    private Key locateKey(io.jsonwebtoken.Header header) {
        if (!(header instanceof ProtectedHeader protectedHeader)
                || !ALGORITHM.equals(protectedHeader.getAlgorithm())
                || !keys.kid().equals(protectedHeader.getKeyId())) {
            throw new UnsupportedJwtException("Unsupported token header");
        }
        return keys.publicKey();
    }

    public record VerifiedToken(UUID userId, Instant issuedAt) {
    }
}
