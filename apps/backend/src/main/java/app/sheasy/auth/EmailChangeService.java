package app.sheasy.auth;

import app.sheasy.auth.email.EmailSender;
import app.sheasy.auth.email.EmailTemplates;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.PiiMasker;
import app.sheasy.devices.DeviceService;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Supplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Change of the account email confirmed by the current and the new address (AUTH-03, release-1 §6.20). Never logs an
 * address (only masked), a code or a refresh token.
 */
@Service
public class EmailChangeService {

    private static final Logger log = LoggerFactory.getLogger(EmailChangeService.class);

    private static final Duration DAY = Duration.ofHours(24);
    private static final String RELAY_SUFFIX = "@privaterelay.appleid.com";
    /** Pauses before the 2nd, 3rd and 4th Redis attempt after commit (rule 13), as {@link LogoutAllService}. */
    static final long[] RETRY_DELAYS_MILLIS = {100, 500, 2000};

    private final EmailCodeService codes;
    private final AuthRateLimitService rateLimits;
    private final AuthLimits limits;
    private final SessionService sessions;
    private final DeviceService devices;
    private final EmailSender sender;
    private final PiiHasher hasher;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate tx;
    private final Clock clock;
    private final String supportEmail;

    public EmailChangeService(EmailCodeService codes, AuthRateLimitService rateLimits, AuthLimits limits,
                              SessionService sessions, DeviceService devices, EmailSender sender, PiiHasher hasher, JdbcTemplate jdbc,
                              TransactionTemplate tx, Clock clock, @Value("${sheasy.support-email}") String supportEmail) {
        this.codes = codes;
        this.rateLimits = rateLimits;
        this.limits = limits;
        this.sessions = sessions;
        this.devices = devices;
        this.sender = sender;
        this.hasher = hasher;
        this.jdbc = jdbc;
        this.tx = tx;
        this.clock = clock;
        this.supportEmail = supportEmail;
    }

    /** Step 1 (rules 2–5): a code to the CURRENT address. {@code newEmail} is already normalized and valid. */
    public EmailCodeService.StartedChallenge start(UUID userId, String newEmail, AppLocale locale, String clientIp) {
        rateLimits.hit("otp:user:email_change:" + userId, limits.userDaily(), DAY, RateLimitReason.USER_DAILY,
                ErrorCode.OTP_SEND_LIMIT);
        String current = currentEmail(userId);
        if (current.equals(newEmail)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid",
                    Map.of("fields", List.of(Map.of("field", "newEmail", "code", "same_as_current"))));
        }
        if (takenByOther(newEmail, userId)) {
            throw emailTaken();
        }
        EmailCodeService.SendClaim claim = codes.claimSend(CodePurpose.email_change_current, current, clientIp);
        return codes.send(claim, current, fields(userId, newEmail, locale),
                code -> EmailTemplates.emailChangeCurrent(current, locale, code, PiiMasker.maskEmail(newEmail)));
    }

    /** Step 2 (rules 6–9): checks the code of the current address, then sends one to the new address. */
    public EmailCodeService.StartedChallenge verifyCurrent(UUID userId, UUID challengeId, String code, String clientIp) {
        Map<String, String> challenge = codes.peek(challengeId, CodePurpose.email_change_current, userId);
        String newEmail = challenge.get("newEmail");
        AppLocale locale = AppLocale.valueOf(challenge.get("locale"));
        // Rule 7: before the code is verified and without changing the challenge.
        if (takenByOther(newEmail, userId)) {
            throw emailTaken();
        }
        EmailCodeService.SendClaim claim = codes.claimSend(CodePurpose.email_change_new, newEmail, clientIp);
        EmailCodeService.VerifiedChallenge verified;
        try {
            verified = codes.verify(challengeId, code, CodePurpose.email_change_current, userId, clientIp);
        } catch (RuntimeException e) {
            codes.release(claim); // nothing is sent to the new address
            throw e;
        }
        try {
            return codes.send(claim, newEmail, fields(userId, newEmail, locale),
                    c -> EmailTemplates.emailChangeNew(newEmail, locale, c));
        } catch (ApiException e) {
            codes.restore(verified); // rule 9: the master may repeat step 2 with the same code
            throw e;
        }
    }

    /** Rule 10: a new code to the new address; the previous {@code email_change_new} challenge is replaced. */
    public EmailCodeService.StartedChallenge resendNew(UUID userId, UUID challengeId, String clientIp) {
        Map<String, String> challenge = codes.peek(challengeId, CodePurpose.email_change_new, userId);
        String newEmail = challenge.get("newEmail");
        AppLocale locale = AppLocale.valueOf(challenge.get("locale"));
        EmailCodeService.SendClaim claim = codes.claimSend(CodePurpose.email_change_new, newEmail, clientIp);
        return codes.send(claim, newEmail, fields(userId, newEmail, locale),
                c -> EmailTemplates.emailChangeNew(newEmail, locale, c));
    }

    /** Steps 11–14: returns the new token pair (a new family, D-84). */
    public SessionService.Tokens confirm(UUID userId, UUID challengeId, String code, String refreshToken, UUID deviceId,
                                         String clientIp) {
        codes.peek(challengeId, CodePurpose.email_change_new, userId);
        sessions.requireActive(userId, refreshToken); // 401 before the code: the challenge is not touched
        EmailCodeService.VerifiedChallenge verified = codes.verify(challengeId, code, CodePurpose.email_change_new, userId,
                clientIp);
        String newEmail = verified.fields().get("newEmail");
        Account old;
        try {
            old = tx.execute(status -> apply(userId, newEmail, deviceId, refreshToken));
        } catch (DuplicateKeyException e) {
            throw emailTaken(); // rolled back; the challenge is already consumed
        }
        notifyOldAddress(userId, old, newEmail);
        // D-84: the caller's family is older than tokens_valid_after, so refresh() would drop it. All families go, the
        // caller gets a new one created after tokens_valid_after.
        retry(() -> sessions.revokeAllInRedis(userId), userId);
        SessionService.Tokens tokens = retry(() -> sessions.issue(userId), userId);
        log.info("email_changed userId={}", userId);
        return tokens;
    }

    /** Rule 12, one transaction; SUP-T7: the change is logged (HMAC of both addresses) in the same transaction. */
    private Account apply(UUID userId, String newEmail, UUID deviceId, String refreshToken) {
        // A support change-email committed after the first check moved tokens_valid_after past the caller's family:
        // checked again under the row lock, so the caller can neither overwrite it nor get a new family.
        if (jdbc.queryForList("SELECT 1 FROM users WHERE id = ? FOR UPDATE", userId).isEmpty()) {
            throw unauthorized();
        }
        sessions.requireActive(userId, refreshToken);
        Account old = change(userId, newEmail, OffsetDateTime.ofInstant(clock.instant(), ZoneOffset.UTC));
        if (old == null) {
            throw unauthorized();
        }
        devices.deleteAllExcept(userId, deviceId);
        return old;
    }

    /**
     * SUP-T3 (specs/support-tools.md §3.3 rule 5): the same database change as {@link #confirm}, every device deleted.
     * Joins the caller's transaction; {@code newEmail} is already normalized and valid. {@code null} when the user does
     * not exist. A unique violation on {@code users.email} is thrown as {@link DuplicateKeyException}.
     */
    public SupportChange applyBySupport(UUID userId, String newEmail) {
        // Microseconds, as stored: changedAt + 7 days equals the lockedUntil the deletion endpoints compute.
        OffsetDateTime now = OffsetDateTime.ofInstant(clock.instant().truncatedTo(ChronoUnit.MICROS), ZoneOffset.UTC);
        Account old = change(userId, newEmail, now);
        return old == null ? null
                : new SupportChange(old.email(), old.locale(), now.toInstant(), devices.deleteAllExcept(userId, null));
    }

    private Account change(UUID userId, String newEmail, OffsetDateTime now) {
        List<Account> rows = jdbc.query("SELECT email, locale FROM users WHERE id = ? FOR UPDATE",
                (rs, row) -> new Account(rs.getString("email"), AppLocale.valueOf(rs.getString("locale"))), userId);
        if (rows.isEmpty()) {
            return null;
        }
        jdbc.update("UPDATE users SET email = ?, email_verified_at = ?, email_is_private_relay = ?, tokens_valid_after = ?, "
                + "updated_at = ? WHERE id = ?", newEmail, now, newEmail.endsWith(RELAY_SUFFIX), now, now, userId);
        jdbc.update("INSERT INTO email_change_log (id, user_id, changed_at, old_email_hash, new_email_hash) VALUES (?, ?, ?, ?, ?)",
                UUID.randomUUID(), userId, now, hasher.hashEmail(rows.get(0).email()), hasher.hashEmail(newEmail));
        return rows.get(0);
    }

    /** Rule 14: a failure is logged and does not fail the request. */
    private void notifyOldAddress(UUID userId, Account old, String newEmail) {
        try {
            sender.send(EmailTemplates.emailChanged(old.email(), old.locale(), PiiMasker.maskEmail(newEmail), supportEmail));
        } catch (RuntimeException e) {
            log.warn("email_changed_notice_failed userId={}", userId);
        }
    }

    private <T> T retry(Supplier<T> action, UUID userId) {
        for (int attempt = 0; ; attempt++) {
            try {
                return action.get();
            } catch (RuntimeException e) {
                if (attempt == RETRY_DELAYS_MILLIS.length) {
                    throw revokeFailed(userId);
                }
                try {
                    Thread.sleep(RETRY_DELAYS_MILLIS[attempt]);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    throw revokeFailed(userId);
                }
            }
        }
    }

    /** The email is already changed and {@code tokens_valid_after} blocks every access token; the master signs in again. */
    private static ApiException revokeFailed(UUID userId) {
        log.error("email_change_revoke_failed userId={}", userId);
        return new ApiException(HttpStatus.INTERNAL_SERVER_ERROR, ErrorCode.INTERNAL_ERROR, "Internal error");
    }

    private String currentEmail(UUID userId) {
        return jdbc.query("SELECT email FROM users WHERE id = ?", (rs, row) -> rs.getString("email"), userId).stream()
                .findFirst().orElseThrow(EmailChangeService::unauthorized);
    }

    private boolean takenByOther(String email, UUID userId) {
        return !jdbc.queryForList("SELECT 1 FROM users WHERE email = ? AND id <> ?", email, userId).isEmpty();
    }

    private static Map<String, String> fields(UUID userId, String newEmail, AppLocale locale) {
        Map<String, String> fields = new LinkedHashMap<>();
        fields.put("userId", userId.toString());
        fields.put("newEmail", newEmail);
        fields.put("locale", locale.name());
        return fields;
    }

    private static ApiException emailTaken() {
        return new ApiException(HttpStatus.CONFLICT, ErrorCode.EMAIL_TAKEN, "Email is already used by another account");
    }

    private static ApiException unauthorized() {
        return new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.UNAUTHORIZED, "Authentication required");
    }

    /** Result of {@link #applyBySupport}; {@code toString} hides the previous address. */
    public record SupportChange(String oldEmail, AppLocale locale, Instant changedAt, int devicesDeleted) {

        @Override
        public String toString() {
            return "SupportChange[changedAt=" + changedAt + ", devicesDeleted=" + devicesDeleted + "]";
        }
    }

    /** {@code toString} hides the address. */
    private record Account(String email, AppLocale locale) {

        @Override
        public String toString() {
            return "Account[***]";
        }
    }
}
