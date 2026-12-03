package app.sheasy.auth;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.config.SheasyProperties;
import app.sheasy.devices.DeviceService;
import app.sheasy.security.JwtService;
import app.sheasy.user.UserRepository;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Sessions (AUTH-01 rules 14–17, release-1 §6.4), reused by AUTH-02/03/04 and PROFILE-04.
 * <ul>
 *   <li>{@code rt:{sha256(token)}} = {@code {userId, familyId, rotatedAt?, childHash?, superseded?}}, TTL 30 days; the raw
 *       refresh token is never stored or logged.</li>
 *   <li>{@code rt:user:{userId}} = sorted set of active families by creation; a token is valid only while its family is
 *       in it, so revoking a family is one {@code ZREM}; max 10 families (the oldest is dropped on the 11th).</li>
 *   <li>Check-and-rotate of one token is one Lua script: parallel refreshes with one token give one rotation plus one
 *       re-rotation inside the 30 s grace (the replaced child is marked {@code superseded}), never two families.</li>
 * </ul>
 */
@Service
public class SessionService {

    private static final Logger log = LoggerFactory.getLogger(SessionService.class);

    public static final Duration REFRESH_TTL = Duration.ofDays(30);
    static final Duration REUSE_GRACE = Duration.ofSeconds(30);
    static final int MAX_FAMILIES = 10;
    private static final String TOKEN = "rt:";
    private static final String USER = "rt:user:";
    private static final int TOKEN_BYTES = 32;
    /**
     * Issued tokens are 43 chars (32 bytes base64url). Anything longer than 64 cannot be ours and is answered as an
     * unknown token without hashing or Redis (security review AUTH-01 I-5; the spec has no maxLength, so no 400).
     */
    static final int MAX_TOKEN_LENGTH = 64;

    private static final RedisScript<Long> ISSUE = new DefaultRedisScript<>("""
            redis.call('HSET', KEYS[1], 'userId', ARGV[1], 'familyId', ARGV[2])
            redis.call('PEXPIRE', KEYS[1], ARGV[4])
            local score = tonumber(ARGV[3])
            local top = redis.call('ZRANGE', KEYS[2], -1, -1, 'WITHSCORES')
            if top[2] and tonumber(top[2]) >= score then score = tonumber(top[2]) + 1 end
            redis.call('ZADD', KEYS[2], score, ARGV[2])
            redis.call('PEXPIRE', KEYS[2], ARGV[4])
            local excess = redis.call('ZCARD', KEYS[2]) - tonumber(ARGV[5])
            if excess > 0 then redis.call('ZPOPMIN', KEYS[2], excess) end
            return excess
            """, Long.class);

    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> ROTATE = new DefaultRedisScript<>("""
            local f = redis.call('HMGET', KEYS[1], 'userId', 'familyId', 'rotatedAt', 'childHash', 'superseded')
            local userId, familyId, rotatedAt, childHash, superseded = f[1], f[2], f[3], f[4], f[5]
            if not userId then return {'invalid'} end
            local userKey = ARGV[6] .. userId
            local score = redis.call('ZSCORE', userKey, familyId)
            if not score then return {'invalid'} end
            if superseded == 'true' then return {'reuse', userId, familyId, score} end
            local now = tonumber(ARGV[2])
            if rotatedAt then
              if now - tonumber(rotatedAt) > tonumber(ARGV[3]) then return {'reuse', userId, familyId, score} end
              if childHash and redis.call('HEXISTS', ARGV[5] .. childHash, 'rotatedAt') == 1 then return {'reuse', userId, familyId, score} end
              if childHash and redis.call('EXISTS', ARGV[5] .. childHash) == 1 then
                redis.call('HSET', ARGV[5] .. childHash, 'superseded', 'true')
              end
              redis.call('HSET', KEYS[1], 'childHash', ARGV[1])
            else
              redis.call('HSET', KEYS[1], 'rotatedAt', ARGV[2], 'childHash', ARGV[1])
            end
            local child = ARGV[5] .. ARGV[1]
            redis.call('HSET', child, 'userId', userId, 'familyId', familyId)
            redis.call('PEXPIRE', child, ARGV[4])
            redis.call('PEXPIRE', userKey, ARGV[4])
            return {'rotated', userId, familyId, score}
            """, List.class);

    private static final RedisScript<Long> REVOKE_ALL_BUT = new DefaultRedisScript<>("""
            local members = redis.call('ZRANGE', KEYS[1], 0, -1)
            local removed = 0
            for _, m in ipairs(members) do
              if m ~= ARGV[1] then redis.call('ZREM', KEYS[1], m); removed = removed + 1 end
            end
            return removed
            """, Long.class);

    private final StringRedisTemplate redis;
    private final JwtService jwtService;
    private final JdbcTemplate jdbc;
    private final Clock clock;
    private final long accessTtlSeconds;
    private final DeviceService devices;
    private final UserRepository users;
    private final SecureRandom random = new SecureRandom();

    public SessionService(StringRedisTemplate redis, JwtService jwtService, JdbcTemplate jdbc, Clock clock,
                          SheasyProperties properties, DeviceService devices, UserRepository users) {
        this.devices = devices;
        this.users = users;
        this.redis = redis;
        this.jwtService = jwtService;
        this.jdbc = jdbc;
        this.clock = clock;
        this.accessTtlSeconds = properties.jwt().accessTokenTtl().toSeconds();
    }

    /** New session (family) for a successful sign-in. */
    public Tokens issue(UUID userId) {
        String refreshToken = newRefreshToken();
        redis.execute(ISSUE, List.of(TOKEN + sha256(refreshToken), USER + userId), userId.toString(),
                UUID.randomUUID().toString(), Long.toString(clock.millis()), Long.toString(REFRESH_TTL.toMillis()),
                Integer.toString(MAX_FAMILIES));
        return tokens(userId, refreshToken);
    }

    /**
     * Rotates a refresh token (rule 15).
     *
     * @throws ApiException {@code 401 INVALID_REFRESH_TOKEN} for unknown, expired, revoked or reused tokens; on reuse all
     *                      sessions of the user are revoked and {@code tokens_valid_after} moves to now; a family started
     *                      before {@code tokens_valid_after} is dropped without that revocation (it survived a failed Redis
     *                      half of logout-all or reuse, and its old token must not end the sessions started after it)
     */
    public Tokens refresh(String refreshToken) {
        if (refreshToken.length() > MAX_TOKEN_LENGTH) {
            throw invalid();
        }
        String newToken = newRefreshToken();
        List<?> result = redis.execute(ROTATE, List.of(TOKEN + sha256(refreshToken)), sha256(newToken),
                Long.toString(clock.millis()), Long.toString(REUSE_GRACE.toMillis()), Long.toString(REFRESH_TTL.toMillis()),
                TOKEN, USER);
        String status = String.valueOf(result.get(0));
        if (!"rotated".equals(status) && !"reuse".equals(status)) {
            throw invalid();
        }
        UUID userId = UUID.fromString(String.valueOf(result.get(1)));
        long familyStartedAt = (long) Double.parseDouble(String.valueOf(result.get(3))); // ZSCORE is a double string
        Optional<Instant> validAfter = users.findTokensValidAfterById(userId);
        // Strict < in ms: tokens_valid_after has µs, and sign-up writes it and issues the first family in the same ms.
        if (validAfter.isEmpty() || familyStartedAt < validAfter.get().toEpochMilli()) {
            redis.opsForZSet().remove(USER + userId, String.valueOf(result.get(2)));
            throw invalid();
        }
        if ("rotated".equals(status)) {
            return tokens(userId, newToken);
        }
        revokeAll(userId);
        log.warn("refresh_token_reuse userId={}", userId);
        throw invalid();
    }

    /** Revokes the session of {@code refreshToken} if it belongs to {@code userId} (logout); otherwise does nothing. */
    public void revoke(UUID userId, String refreshToken) {
        if (refreshToken.length() > MAX_TOKEN_LENGTH) {
            return;
        }
        String key = TOKEN + sha256(refreshToken);
        List<Object> fields = redis.opsForHash().multiGet(key, List.<Object>of("userId", "familyId"));
        if (userId.toString().equals(fields.get(0)) && fields.get(1) != null) {
            redis.opsForZSet().remove(USER + userId, fields.get(1));
            redis.delete(key);
        }
    }

    /**
     * Refresh-token reuse: Redis first (the thief's refresh token must die at once), then the database half. Logout-all
     * (AUTH-04) calls the two halves itself: database in one transaction, Redis after commit with retries.
     */
    public void revokeAll(UUID userId) {
        revokeAllInRedis(userId);
        revokeAllInDb(userId);
    }

    /**
     * Database half of the revocation: {@code tokens_valid_after = now} and all devices of the user (F-1: a stolen
     * session must not keep receiving push), in one transaction when called through the bean (AUTH-04).
     *
     * @return number of devices deleted
     */
    @Transactional
    public int revokeAllInDb(UUID userId) {
        jdbc.update("UPDATE users SET tokens_valid_after = ?, updated_at = ? WHERE id = ?", now(), now(), userId);
        return devices.deleteAll(userId);
    }

    /**
     * Redis half: dropping {@code rt:user:{userId}} invalidates every family, including {@code superseded} children,
     * because a token is valid only while its family is in that set. Idempotent.
     *
     * @return number of families that were active
     */
    public long revokeAllInRedis(UUID userId) {
        Long families = redis.opsForZSet().zCard(USER + userId);
        redis.delete(USER + userId);
        return families == null ? 0 : families;
    }

    /** Revokes every session of the user except the family of {@code keepRefreshToken} (AUTH-03). */
    public void revokeAllExcept(UUID userId, String keepRefreshToken) {
        Object family = redis.opsForHash().get(TOKEN + sha256(keepRefreshToken), "familyId");
        redis.execute(REVOKE_ALL_BUT, List.of(USER + userId), family == null ? "" : family.toString());
    }

    /**
     * Read-only check that {@code refreshToken} is an active token of {@code userId}: known, not rotated, not
     * {@code superseded}, its family still in {@code rt:user:{userId}} and not older than {@code tokens_valid_after}
     * (D-83). Nothing is rotated or removed (AUTH-03 rule 11.2).
     *
     * @throws ApiException {@code 401 INVALID_REFRESH_TOKEN}
     */
    public void requireActive(UUID userId, String refreshToken) {
        if (refreshToken.length() > MAX_TOKEN_LENGTH) {
            throw invalid();
        }
        List<Object> fields = redis.opsForHash().multiGet(TOKEN + sha256(refreshToken),
                List.<Object>of("userId", "familyId", "rotatedAt", "superseded"));
        if (!userId.toString().equals(fields.get(0)) || fields.get(1) == null || fields.get(2) != null
                || fields.get(3) != null) {
            throw invalid();
        }
        Double started = redis.opsForZSet().score(USER + userId, fields.get(1));
        Optional<Instant> validAfter = users.findTokensValidAfterById(userId);
        if (started == null || validAfter.isEmpty() || started.longValue() < validAfter.get().toEpochMilli()) {
            throw invalid();
        }
    }

    private Tokens tokens(UUID userId, String refreshToken) {
        return new Tokens(jwtService.issueAccessToken(userId), refreshToken, accessTtlSeconds, REFRESH_TTL.toSeconds());
    }

    private OffsetDateTime now() {
        return OffsetDateTime.ofInstant(clock.instant(), ZoneOffset.UTC);
    }

    private String newRefreshToken() {
        byte[] bytes = new byte[TOKEN_BYTES];
        random.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    static String sha256(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }

    private static ApiException invalid() {
        return new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.INVALID_REFRESH_TOKEN, "Refresh token is invalid");
    }

    /** {@code toString} hides the tokens. */
    public record Tokens(String accessToken, String refreshToken, long expiresInSeconds, long refreshExpiresInSeconds) {

        @Override
        public String toString() {
            return "Tokens[***]";
        }
    }
}
