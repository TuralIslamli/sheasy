package app.sheasy.auth;

import app.sheasy.auth.email.EmailMessage;
import app.sheasy.auth.email.EmailSender;
import app.sheasy.auth.email.EmailTemplates;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.PiiMasker;
import app.sheasy.common.logging.SafeThrowable;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.ratelimit.SlidingWindowCounter;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

/**
 * Email code challenges (AUTH-01 rules 3–10a, release-1 §6.2): limits, code generation, sending and atomic verification.
 * Shared by sign-in (AUTH-01), change of email (AUTH-03) and account deletion (PROFILE-04). Never logs the code, a token
 * or a raw email (only {@code a***@gmail.com}); Redis holds only HMAC pseudonyms, the code hash and the encrypted address.
 */
@Service
public class EmailCodeService {

    private static final Logger log = LoggerFactory.getLogger(EmailCodeService.class);

    private static final Duration HOUR = Duration.ofHours(1);
    private static final Duration DAY = Duration.ofHours(24);

    private final CodeChallengeStore store;
    private final AuthRateLimitService rateLimits;
    private final AuthLimits limits;
    private final EmailDailyCap dailyCap;
    private final EmailSender sender;
    private final PiiHasher hasher;
    private final ChallengeEmailCipher cipher;
    private final AuthMetrics metrics;
    private final byte[] pepper;
    private final SecureRandom random = new SecureRandom();

    public EmailCodeService(CodeChallengeStore store, AuthRateLimitService rateLimits, AuthLimits limits,
                            EmailDailyCap dailyCap, EmailSender sender, PiiHasher hasher, ChallengeEmailCipher cipher,
                            AuthMetrics metrics, AuthProperties properties) {
        this.store = store;
        this.rateLimits = rateLimits;
        this.limits = limits;
        this.dailyCap = dailyCap;
        this.sender = sender;
        this.hasher = hasher;
        this.cipher = cipher;
        this.metrics = metrics;
        this.pepper = properties.otpPepper().getBytes(StandardCharsets.UTF_8);
    }

    /**
     * Sends a sign-in code to {@code email} (already normalized). The result and the work done do not depend on whether
     * an account exists (no enumeration, rule 2).
     *
     * @throws RateLimitExceededException for every limit of rules 4–7 and the lock of rule 10
     * @throws ApiException {@code 503 EMAIL_SEND_FAILED} when the provider did not accept the email
     */
    public StartedChallenge startSignIn(String email, AppLocale locale, String clientIp) {
        CodePurpose purpose = CodePurpose.sign_in;
        String emailHash = hasher.hash(email);
        CodeChallengeStore.CooldownClaim cooldown;
        try {
            cooldown = checkSendLimits(purpose, emailHash, hasher.hash(clientIp));
        } catch (RateLimitExceededException e) {
            metrics.codeRequest(purpose, "rejected");
            throw e;
        }
        UUID challengeId = UUID.randomUUID();
        try {
            String code = newCode();
            store.create(challengeId, purpose, emailHash, codeHash(code, challengeId),
                    Map.of("emailEnc", cipher.encrypt(email, challengeId)));
            sender.send(EmailTemplates.signInCode(email, locale, code));
        } catch (RuntimeException e) {
            // Rule 9: the challenge is deleted; per-address and global counters are not incremented (per-IP already is);
            // the cooldown taken before sending is given back.
            store.delete(challengeId);
            store.releaseCooldown(purpose, emailHash, cooldown);
            metrics.codeRequest(purpose, "send_failed");
            log.warn("Sign-in code email to {} not sent: {}", PiiMasker.maskEmail(email), SafeThrowable.describe(e));
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, ErrorCode.EMAIL_SEND_FAILED, "Email could not be sent");
        }
        rateLimits.record(addrKey("h", emailHash), HOUR);
        rateLimits.record(addrKey("d", emailHash), DAY);
        dailyCap.recordSent();
        store.markSent(challengeId, purpose, emailHash);
        metrics.codeRequest(purpose, "sent");
        log.info("Sign-in code sent to {}", PiiMasker.maskEmail(email));
        return new StartedChallenge(challengeId, CodeChallengeStore.CHALLENGE_TTL.toSeconds(),
                CodeChallengeStore.RESEND_COOLDOWN.toSeconds());
    }

    /**
     * Limits of rules 4–7 and the lock for a code to {@code toEmail}, and the atomic resend cooldown, taken before
     * anything is sent (AUTH-03). Give the claim back with {@link #release} when no email goes out.
     *
     * @throws RateLimitExceededException the matching {@code 429}
     */
    public SendClaim claimSend(CodePurpose purpose, String toEmail, String clientIp) {
        String emailHash = hasher.hash(toEmail);
        try {
            return new SendClaim(purpose, emailHash, checkSendLimits(purpose, emailHash, hasher.hash(clientIp)));
        } catch (RateLimitExceededException e) {
            metrics.codeRequest(purpose, "rejected");
            throw e;
        }
    }

    public void release(SendClaim claim) {
        store.releaseCooldown(claim.purpose(), claim.emailHash(), claim.cooldown());
    }

    /**
     * Creates a challenge with {@code fields} (userId, newEmail, locale, …) and sends the email built from the code.
     * On a provider error the challenge is deleted, the claim is given back and counters stay as they were (rule 9).
     *
     * @throws ApiException {@code 503 EMAIL_SEND_FAILED}
     */
    public StartedChallenge send(SendClaim claim, String toEmail, Map<String, String> fields,
                                 Function<String, EmailMessage> message) {
        UUID challengeId = UUID.randomUUID();
        try {
            String code = newCode();
            store.create(challengeId, claim.purpose(), claim.emailHash(), codeHash(code, challengeId), fields);
            sender.send(message.apply(code));
        } catch (RuntimeException e) {
            store.delete(challengeId);
            store.releaseCooldown(claim.purpose(), claim.emailHash(), claim.cooldown());
            metrics.codeRequest(claim.purpose(), "send_failed");
            log.warn("Code email ({}) to {} not sent: {}", claim.purpose(), PiiMasker.maskEmail(toEmail), SafeThrowable.describe(e));
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, ErrorCode.EMAIL_SEND_FAILED, "Email could not be sent");
        }
        rateLimits.record(addrKey("h", claim.emailHash()), HOUR);
        rateLimits.record(addrKey("d", claim.emailHash()), DAY);
        dailyCap.recordSent();
        store.markSent(challengeId, claim.purpose(), claim.emailHash());
        metrics.codeRequest(claim.purpose(), "sent");
        log.info("Code ({}) sent to {}", claim.purpose(), PiiMasker.maskEmail(toEmail));
        return new StartedChallenge(challengeId, CodeChallengeStore.CHALLENGE_TTL.toSeconds(),
                CodeChallengeStore.RESEND_COOLDOWN.toSeconds());
    }

    /**
     * Reads a live challenge of {@code purpose} and {@code userId} without consuming it (pre-checks of AUTH-03).
     *
     * @throws ApiException {@code 400 OTP_EXPIRED} for a missing, expired, foreign or other-purpose challenge
     * @throws RateLimitExceededException {@code 429 OTP_ATTEMPTS_EXCEEDED} when the challenge died of 3 wrong codes
     */
    public Map<String, String> peek(UUID challengeId, CodePurpose purpose, UUID userId) {
        Map<String, String> fields = store.peek(challengeId);
        if (!purpose.name().equals(fields.get("purpose")) || !userId.toString().equals(fields.get("userId"))) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OTP_EXPIRED, "Code expired or unknown");
        }
        if (!fields.containsKey("codeHash")) {
            long locked = store.lockRemainingSeconds(purpose, fields.get("emailHash"));
            if (locked > 0) {
                throw rateLimits.reject(RateLimitReason.ATTEMPTS_LOCKED, ErrorCode.OTP_ATTEMPTS_EXCEEDED, locked);
            }
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OTP_EXPIRED, "Code expired or unknown");
        }
        return fields;
    }

    /** Rules 4–7 and the lock; the last step atomically takes the resend cooldown (R-1) and returns it. */
    private CodeChallengeStore.CooldownClaim checkSendLimits(CodePurpose purpose, String emailHash, String ipHash) {
        // Rule 6: every request counts in both windows, including rejected ones; one 429 (and one metric increment).
        SlidingWindowCounter.Decision daily = rateLimits.count("otp:ip:d:" + ipHash, limits.ipDaily(), DAY);
        SlidingWindowCounter.Decision hourly = rateLimits.count("otp:ip:h:" + ipHash, limits.ipHourly(), HOUR);
        if (!daily.allowed()) {
            rateLimits.reject(RateLimitReason.IP_DAILY, ErrorCode.RATE_LIMITED, daily.retryAfterSeconds());
        }
        if (!hourly.allowed()) {
            rateLimits.reject(RateLimitReason.IP_HOURLY, ErrorCode.RATE_LIMITED, hourly.retryAfterSeconds());
        }
        long locked = store.lockRemainingSeconds(purpose, emailHash);
        if (locked > 0) {
            rateLimits.reject(RateLimitReason.ATTEMPTS_LOCKED, ErrorCode.OTP_ATTEMPTS_EXCEEDED, locked);
        }
        long cooldown = store.cooldownRemainingSeconds(purpose, emailHash);
        if (cooldown > 0) {
            rateLimits.reject(RateLimitReason.RESEND_TOO_EARLY, ErrorCode.OTP_RESEND_TOO_EARLY, cooldown);
        }
        rateLimits.check(addrKey("d", emailHash), limits.addrDaily(), DAY, RateLimitReason.ADDR_DAILY, ErrorCode.OTP_SEND_LIMIT);
        rateLimits.check(addrKey("h", emailHash), limits.addrHourly(), HOUR, RateLimitReason.ADDR_HOURLY, ErrorCode.OTP_SEND_LIMIT);
        if (dailyCap.sentToday() >= dailyCap.effectiveCap()) {
            rateLimits.reject(RateLimitReason.GLOBAL_CAP, ErrorCode.RATE_LIMITED, dailyCap.secondsUntilLocalMidnight());
        }
        // The read above gives the usual answer; this atomic step closes the race of parallel requests (R-1), so at most
        // one email per address + purpose per 60 s, which also bounds the per-address limits (overshoot ≤ 1 per purpose).
        CodeChallengeStore.CooldownClaim claim = store.claimCooldown(purpose, emailHash);
        if (!claim.claimed()) {
            rateLimits.reject(RateLimitReason.RESEND_TOO_EARLY, ErrorCode.OTP_RESEND_TOO_EARLY, claim.retryAfterSeconds());
        }
        return claim;
    }

    /**
     * Checks a code atomically (rule 10a). {@code userId} must equal the one stored with the challenge ({@code null} for
     * sign-in).
     *
     * @throws ApiException {@code 400 OTP_EXPIRED}, {@code 400 OTP_INVALID} (details.attemptsLeft)
     * @throws RateLimitExceededException {@code 429 OTP_ATTEMPTS_EXCEEDED} or {@code 429 RATE_LIMITED} (wrong codes per IP)
     */
    public VerifiedChallenge verify(UUID challengeId, String code, CodePurpose purpose, UUID userId, String clientIp) {
        String ipKey = "otp:verify:ip:" + hasher.hash(clientIp);
        rateLimits.check(ipKey, limits.verifyIpHourly(), HOUR, RateLimitReason.VERIFY_IP, ErrorCode.RATE_LIMITED);
        CodeChallengeStore.VerifyResult result = store.verify(challengeId, codeHash(code, challengeId), purpose, userId);
        switch (result.status()) {
            case OK -> {
                return new VerifiedChallenge(challengeId, cipher.decrypt(result.fields().get("emailEnc"), challengeId),
                        result.fields(), result.remainingTtlMillis());
            }
            case WRONG -> {
                rateLimits.record(ipKey, HOUR);
                Map<String, Object> details = new LinkedHashMap<>();
                details.put("attemptsLeft", result.attemptsLeft());
                throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OTP_INVALID, "Code is wrong", details);
            }
            case EXCEEDED -> {
                rateLimits.record(ipKey, HOUR);
                throw rateLimits.reject(RateLimitReason.ATTEMPTS_LOCKED, ErrorCode.OTP_ATTEMPTS_EXCEEDED,
                        result.retryAfterSeconds());
            }
            case LOCKED -> throw rateLimits.reject(RateLimitReason.ATTEMPTS_LOCKED, ErrorCode.OTP_ATTEMPTS_EXCEEDED,
                    result.retryAfterSeconds());
            default -> throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.OTP_EXPIRED, "Code expired or unknown");
        }
    }

    /** Makes a consumed challenge valid again (same id, code, attempts, remaining TTL), rule 11. */
    public void restore(VerifiedChallenge challenge) {
        store.restore(challenge.challengeId(), challenge.fields(), challenge.remainingTtlMillis());
    }

    String codeHash(String code, UUID challengeId) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            digest.update(code.getBytes(StandardCharsets.UTF_8));
            digest.update(pepper);
            digest.update(challengeId.toString().getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest.digest());
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }

    private String newCode() {
        return String.format("%06d", random.nextInt(1_000_000));
    }

    private static String addrKey(String window, String emailHash) {
        return "otp:mail:" + window + ":" + emailHash;
    }

    /** A resend cooldown taken for {@code emailHash} + {@code purpose} by {@link #claimSend}. */
    public record SendClaim(CodePurpose purpose, String emailHash, CodeChallengeStore.CooldownClaim cooldown) {
    }

    public record StartedChallenge(UUID challengeId, long expiresInSeconds, long resendAvailableInSeconds) {
    }

    /**
     * A challenge consumed by a correct code. {@code email} is the address it was sent to (sign-in only, else
     * {@code null}); {@code fields} and {@code remainingTtlMillis} allow {@link #restore}. {@code toString} hides the email.
     */
    public record VerifiedChallenge(UUID challengeId, String email, Map<String, String> fields, long remainingTtlMillis) {

        @Override
        public String toString() {
            return "VerifiedChallenge[" + challengeId + "]";
        }
    }
}
