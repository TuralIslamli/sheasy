package app.sheasy.auth;

import java.time.Clock;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicLong;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Redis state of email code challenges (data-models §14): {@code otp:ch:{id}}, {@code otp:last:*}, {@code otp:cur:*},
 * {@code otp:lock:*}. Expiry decisions use the application {@link Clock} (fields {@code expiresAt}, lock value =
 * locked-until millis, cooldown value = sent-at millis); Redis TTLs equal the same durations and only clean up.
 * <p>
 * <b>Atomic verification (F-02).</b> {@link #verify} is one Lua script for every purpose: lock check → challenge and
 * purpose / user check → hash comparison → on match {@code DEL}, on mismatch {@code HINCRBY attempts}, and at the 3rd
 * mismatch {@code DEL} + lock {@code PX 600000}. No Java code reads {@code attempts} and writes it back. After the 3rd
 * mismatch the challenge key keeps only a code-less marker {@code {emailHash, purpose, userId}} for the lock time, so
 * parallel and later verifies of that challenge answer {@code locked} (429) instead of {@code expired}; it can never match.
 */
@Component
public class CodeChallengeStore {

    public static final Duration CHALLENGE_TTL = Duration.ofSeconds(600);
    public static final Duration RESEND_COOLDOWN = Duration.ofSeconds(60);
    public static final Duration LOCK_TTL = Duration.ofSeconds(600);
    public static final int MAX_ATTEMPTS = 3;

    private static final String CHALLENGE = "otp:ch:";
    private static final String LOCK = "otp:lock:";

    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> VERIFY = new DefaultRedisScript<>("""
            local ch = KEYS[1]
            local f = redis.call('HMGET', ch, 'emailHash', 'purpose', 'codeHash', 'attempts', 'expiresAt', 'userId')
            local emailHash, purpose, codeHash, expiresAt, userId = f[1], f[2], f[3], f[5], f[6]
            if not emailHash then return {'expired'} end
            if purpose ~= ARGV[2] or (userId or '') ~= ARGV[3] then return {'expired'} end
            local now = tonumber(ARGV[4])
            local lockKey = ARGV[7] .. purpose .. ':' .. emailHash
            local lockedUntil = redis.call('GET', lockKey)
            if lockedUntil and tonumber(lockedUntil) > now then
              return {'locked', tostring(tonumber(lockedUntil) - now)}
            end
            if not codeHash or tonumber(expiresAt) <= now then
              redis.call('DEL', ch)
              return {'expired'}
            end
            if codeHash == ARGV[1] then
              local ttl = redis.call('PTTL', ch)
              local all = redis.call('HGETALL', ch)
              redis.call('DEL', ch)
              local out = {'ok', tostring(ttl)}
              for i = 1, #all do out[#out + 1] = all[i] end
              return out
            end
            local attempts = redis.call('HINCRBY', ch, 'attempts', 1)
            if attempts >= tonumber(ARGV[6]) then
              redis.call('DEL', ch)
              redis.call('HSET', ch, 'emailHash', emailHash, 'purpose', purpose, 'userId', userId or '')
              redis.call('PEXPIRE', ch, ARGV[5])
              redis.call('SET', lockKey, tostring(now + tonumber(ARGV[5])), 'PX', ARGV[5])
              return {'exceeded'}
            end
            return {'wrong', tostring(tonumber(ARGV[6]) - attempts)}
            """, List.class);

    /** Creates the hash only if the key does not exist (also used to restore a consumed challenge). */
    private static final RedisScript<Long> PUT = new DefaultRedisScript<>("""
            if redis.call('EXISTS', KEYS[1]) == 1 then return 0 end
            redis.call('HSET', KEYS[1], unpack(ARGV, 2))
            redis.call('PEXPIRE', KEYS[1], ARGV[1])
            return 1
            """, Long.class);

    /**
     * Resend cooldown taken before sending (security review R-1): like {@code SET otp:last:* NX PX 60000}, but "free"
     * is decided by the stored sent-at millis and the application clock. Returns {@code {1, value}} when taken,
     * {@code {0, remainingMillis}} when another code was sent less than 60 s ago.
     */
    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> CLAIM_COOLDOWN = new DefaultRedisScript<>("""
            local now = tonumber(ARGV[1])
            local cooldown = tonumber(ARGV[2])
            local sentAt = redis.call('GET', KEYS[1])
            if sentAt and tonumber(sentAt) + cooldown > now then
              return {0, tostring(tonumber(sentAt) + cooldown - now)}
            end
            redis.call('SET', KEYS[1], ARGV[1], 'PX', ARGV[2])
            return {1, ARGV[1]}
            """, List.class);

    /** Releases a cooldown taken by this request only (value compare), after the email was not sent. */
    private static final RedisScript<Long> RELEASE_COOLDOWN = new DefaultRedisScript<>("""
            if redis.call('GET', KEYS[1]) == ARGV[1] then return redis.call('DEL', KEYS[1]) end
            return 0
            """, Long.class);

    /** Current challenge pointer; deletes the previous challenge of the same address + purpose. */
    private static final RedisScript<Long> MARK_SENT = new DefaultRedisScript<>("""
            local old = redis.call('GET', KEYS[1])
            redis.call('SET', KEYS[1], ARGV[1], 'PX', ARGV[2])
            if old and old ~= ARGV[1] then redis.call('DEL', ARGV[3] .. old) end
            return 1
            """, Long.class);

    private final StringRedisTemplate redis;
    private final Clock clock;
    private final AtomicLong comparisons = new AtomicLong();

    public CodeChallengeStore(StringRedisTemplate redis, Clock clock) {
        this.redis = redis;
        this.clock = clock;
    }

    /** Stores a new challenge with {@code attempts = 0}; {@code extra} holds optional fields (emailEnc, userId, …). */
    public void create(UUID challengeId, CodePurpose purpose, String emailHash, String codeHash, Map<String, String> extra) {
        Map<String, String> fields = new LinkedHashMap<>();
        fields.put("emailHash", emailHash);
        fields.put("purpose", purpose.name());
        fields.put("codeHash", codeHash);
        fields.put("attempts", "0");
        fields.put("expiresAt", Long.toString(clock.millis() + CHALLENGE_TTL.toMillis()));
        fields.putAll(extra);
        put(challengeId, CHALLENGE_TTL.toMillis(), fields);
    }

    public void delete(UUID challengeId) {
        redis.delete(CHALLENGE + challengeId);
    }

    /** After the email was accepted: invalidates the previous challenge (the cooldown was taken by {@link #claimCooldown}). */
    public void markSent(UUID challengeId, CodePurpose purpose, String emailHash) {
        redis.execute(MARK_SENT, List.of("otp:cur:" + purpose + ":" + emailHash), challengeId.toString(),
                Long.toString(CHALLENGE_TTL.toMillis()), CHALLENGE);
    }

    /**
     * Atomically takes the 60 s resend cooldown of the address + purpose before the email is sent (R-1): of parallel
     * requests only one gets it.
     */
    public CooldownClaim claimCooldown(CodePurpose purpose, String emailHash) {
        List<?> result = redis.execute(CLAIM_COOLDOWN, List.of(lastKey(purpose, emailHash)),
                Long.toString(clock.millis()), Long.toString(RESEND_COOLDOWN.toMillis()));
        String value = String.valueOf(result.get(1));
        if ("1".equals(String.valueOf(result.get(0)))) {
            return new CooldownClaim(true, 0, value);
        }
        return new CooldownClaim(false, Math.max(1, (Long.parseLong(value) + 999) / 1000), null);
    }

    /** Gives back a cooldown taken by {@link #claimCooldown} when no email was sent (rule 9). */
    public void releaseCooldown(CodePurpose purpose, String emailHash, CooldownClaim claim) {
        redis.execute(RELEASE_COOLDOWN, List.of(lastKey(purpose, emailHash)), claim.value());
    }

    /** Seconds until a new code may be sent to the address for the purpose; 0 = now. */
    public long cooldownRemainingSeconds(CodePurpose purpose, String emailHash) {
        String sentAt = redis.opsForValue().get(lastKey(purpose, emailHash));
        return remainingSeconds(sentAt == null ? null : Long.parseLong(sentAt) + RESEND_COOLDOWN.toMillis());
    }

    /** Seconds until the lock after 3 wrong codes ends; 0 = not locked. */
    public long lockRemainingSeconds(CodePurpose purpose, String emailHash) {
        String lockedUntil = redis.opsForValue().get(LOCK + purpose + ":" + emailHash);
        return remainingSeconds(lockedUntil == null ? null : Long.parseLong(lockedUntil));
    }

    public VerifyResult verify(UUID challengeId, String codeHash, CodePurpose purpose, UUID userId) {
        List<?> result = redis.execute(VERIFY, List.of(CHALLENGE + challengeId), codeHash, purpose.name(),
                userId == null ? "" : userId.toString(), Long.toString(clock.millis()),
                Long.toString(LOCK_TTL.toMillis()), Integer.toString(MAX_ATTEMPTS), LOCK);
        String status = String.valueOf(result.get(0));
        return switch (status) {
            case "ok" -> {
                comparisons.incrementAndGet();
                Map<String, String> fields = new LinkedHashMap<>();
                for (int i = 2; i + 1 < result.size(); i += 2) {
                    fields.put(String.valueOf(result.get(i)), String.valueOf(result.get(i + 1)));
                }
                yield new VerifyResult(VerifyStatus.OK, 0, 0, fields, Long.parseLong(String.valueOf(result.get(1))));
            }
            case "wrong" -> {
                comparisons.incrementAndGet();
                yield new VerifyResult(VerifyStatus.WRONG, Integer.parseInt(String.valueOf(result.get(1))), 0, Map.of(), 0);
            }
            case "exceeded" -> {
                comparisons.incrementAndGet();
                yield new VerifyResult(VerifyStatus.EXCEEDED, 0, LOCK_TTL.toSeconds(), Map.of(), 0);
            }
            case "locked" -> new VerifyResult(VerifyStatus.LOCKED, 0,
                    Math.max(1, (Long.parseLong(String.valueOf(result.get(1))) + 999) / 1000), Map.of(), 0);
            default -> new VerifyResult(VerifyStatus.EXPIRED, 0, 0, Map.of(), 0);
        };
    }

    /**
     * Re-creates a challenge consumed by a correct code (same id, code hash and attempts, remaining TTL), e.g. after
     * {@code LEGAL_VERSION_MISMATCH} (AUTH-01 rule 11). Does nothing if the TTL has run out.
     */
    public void restore(UUID challengeId, Map<String, String> fields, long remainingTtlMillis) {
        if (remainingTtlMillis > 0 && !fields.isEmpty()) {
            put(challengeId, remainingTtlMillis, fields);
        }
    }

    /**
     * Reads a challenge without consuming it (AUTH-03 pre-checks): all stored fields, or an empty map when it is missing
     * or past its {@code expiresAt}. A code-less lock marker (after the 3rd wrong code) is returned as is.
     */
    public Map<String, String> peek(UUID challengeId) {
        Map<Object, Object> raw = redis.opsForHash().entries(CHALLENGE + challengeId);
        Map<String, String> fields = new LinkedHashMap<>();
        raw.forEach((name, value) -> fields.put(String.valueOf(name), String.valueOf(value)));
        String expiresAt = fields.get("expiresAt");
        if (fields.containsKey("codeHash") && (expiresAt == null || Long.parseLong(expiresAt) <= clock.millis())) {
            return Map.of();
        }
        return fields;
    }

    /** Number of code-hash comparisons performed by the verify script (test hook, AUTH-01 AC F-02). */
    public long comparisons() {
        return comparisons.get();
    }

    private void put(UUID challengeId, long ttlMillis, Map<String, String> fields) {
        List<String> args = new ArrayList<>();
        args.add(Long.toString(ttlMillis));
        fields.forEach((name, value) -> {
            args.add(name);
            args.add(value);
        });
        redis.execute(PUT, List.of(CHALLENGE + challengeId), args.toArray());
    }

    private long remainingSeconds(Long untilMillis) {
        if (untilMillis == null) {
            return 0;
        }
        long remaining = untilMillis - clock.millis();
        return remaining <= 0 ? 0 : (remaining + 999) / 1000;
    }

    private static String lastKey(CodePurpose purpose, String emailHash) {
        return "otp:last:" + purpose + ":" + emailHash;
    }

    public enum VerifyStatus { OK, WRONG, EXCEEDED, LOCKED, EXPIRED }

    /** {@code value} identifies this request's cooldown for {@link #releaseCooldown}. */
    public record CooldownClaim(boolean claimed, long retryAfterSeconds, String value) {
    }

    /**
     * @param attemptsLeft      for {@code WRONG}
     * @param retryAfterSeconds for {@code EXCEEDED} and {@code LOCKED}
     * @param fields            for {@code OK}: the stored fields (for {@link #restore})
     * @param remainingTtlMillis for {@code OK}
     */
    public record VerifyResult(VerifyStatus status, int attemptsLeft, long retryAfterSeconds, Map<String, String> fields,
                               long remainingTtlMillis) {
    }
}
