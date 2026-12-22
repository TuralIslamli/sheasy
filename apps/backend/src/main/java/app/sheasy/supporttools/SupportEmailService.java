package app.sheasy.supporttools;

import app.sheasy.auth.AccountDeletionService;
import app.sheasy.auth.EmailChangeService;
import app.sheasy.auth.SessionService;
import app.sheasy.auth.api.NormalizedEmail;
import app.sheasy.auth.email.EmailMessage;
import app.sheasy.auth.email.EmailSender;
import app.sheasy.auth.email.EmailTemplates;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.PiiMasker;
import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * SUP-T3 {@code change-email} (specs/support-tools.md §3.3): the in-app change (AUTH-03 rule 12, SUP-T7 log) without codes,
 * every device and session revoked, notices to the previous and the new address. Never logs or stores an address; the
 * preview returns the new address in full only to the loopback terminal (§2.4 rule 10).
 */
@Service
public class SupportEmailService {

    private static final Logger log = LoggerFactory.getLogger(SupportEmailService.class);
    static final String ACTION = "change_email";
    private static final String RELAY_SUFFIX = "@privaterelay.appleid.com";

    private final EmailChangeService emailChanges;
    private final SessionService sessions;
    private final SupportSessionService supportSessions;
    private final SupportActionLog actions;
    private final EmailSender sender;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate transactions;
    private final String supportEmail;

    public SupportEmailService(EmailChangeService emailChanges, SessionService sessions, SupportSessionService supportSessions,
                               SupportActionLog actions, EmailSender sender, JdbcTemplate jdbc, TransactionTemplate transactions,
                               @Value("${sheasy.support-email}") String supportEmail) {
        this.emailChanges = emailChanges;
        this.sessions = sessions;
        this.supportSessions = supportSessions;
        this.actions = actions;
        this.sender = sender;
        this.jdbc = jdbc;
        this.transactions = transactions;
        this.supportEmail = supportEmail;
    }

    /** Rule 1 (before any lookup): trim, lower case, the format of {@code users_email_ck}, ≤ 254 chars. */
    static String normalize(String newEmail) {
        String email = newEmail == null ? null : newEmail.trim().toLowerCase(Locale.ROOT);
        if (email == null || email.isEmpty()) {
            throw invalidField("required");
        }
        if (email.length() > 254 || !NormalizedEmail.PATTERN.matcher(email).matches()) {
            throw invalidField("invalid");
        }
        return email;
    }

    public Object changeEmail(SupportCall call, UUID userId, String rawNewEmail, boolean confirm) {
        String newEmail = normalize(rawNewEmail);
        String current = jdbc.query("SELECT email FROM users WHERE id = ?", (rs, row) -> rs.getString("email"), userId)
                .stream().findFirst().orElseThrow(() -> refused(call, userId, notFound()));
        if (current.equals(newEmail)) {
            throw refused(call, userId, new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR,
                    "Request is invalid", Map.of("fields", List.of(Map.of("field", "newEmail", "code", "same_as_current")))));
        }
        if (!jdbc.queryForList("SELECT 1 FROM users WHERE email = ? AND id <> ?", newEmail, userId).isEmpty()) {
            throw refused(call, userId, emailTaken());
        }
        if (!confirm) {
            int devices = jdbc.queryForObject("SELECT count(*) FROM devices WHERE user_id = ?", Integer.class, userId);
            long families = sessions.activeFamilies(userId);
            actions.record(call, ACTION, userId, "preview");
            return new Preview(userId, true, PiiMasker.maskEmail(current), newEmail, newEmail.endsWith(RELAY_SUFFIX), devices,
                    families, linkedProviders(userId));
        }
        EmailChangeService.SupportChange change;
        try {
            change = transactions.execute(status -> {
                EmailChangeService.SupportChange applied = emailChanges.applyBySupport(userId, newEmail);
                if (applied != null) {
                    actions.record(call, ACTION, userId, "ok");
                }
                return applied;
            });
        } catch (DuplicateKeyException e) {
            throw refused(call, userId, emailTaken()); // rolled back: no change, no log row, no «ok» row
        }
        if (change == null) {
            throw refused(call, userId, notFound()); // deleted in parallel
        }
        Long families = supportSessions.revokeInRedis(userId);
        String noticeOld = send(userId, "old", EmailTemplates.emailChanged(change.oldEmail(), change.locale(),
                PiiMasker.maskEmail(newEmail), supportEmail));
        String noticeNew = send(userId, "new", EmailTemplates.emailSetBySupport(newEmail, change.locale(), supportEmail));
        return new Result(userId, false, PiiMasker.maskEmail(newEmail), change.changedAt(), change.devicesDeleted(),
                families == null ? 0 : families, families == null ? "failed" : "ok", noticeOld, noticeNew,
                change.changedAt().plus(AccountDeletionService.EMAIL_CHANGE_LOCK));
    }

    /** Rule 7: a send failure is reported, never thrown. */
    private String send(UUID userId, String target, EmailMessage message) {
        try {
            sender.send(message);
            return "sent";
        } catch (RuntimeException e) {
            log.warn("support_email_notice_failed userId={} target={}", userId, target);
            return "failed";
        }
    }

    private List<String> linkedProviders(UUID userId) {
        return jdbc.queryForList("SELECT DISTINCT provider FROM auth_identities WHERE user_id = ? ORDER BY provider", String.class,
                userId);
    }

    /** Own transaction (autocommit): the refusal is recorded, nothing else changes (§5.3 rule 3). */
    private ApiException refused(SupportCall call, UUID userId, ApiException error) {
        actions.record(call, ACTION, userId, error.code().name());
        return error;
    }

    private static ApiException invalidField(String code) {
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid",
                Map.of("fields", List.of(Map.of("field", "newEmail", "code", code))));
    }

    private static ApiException notFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Account not found");
    }

    private static ApiException emailTaken() {
        return new ApiException(HttpStatus.CONFLICT, ErrorCode.EMAIL_TAKEN, "Email is already used by another account");
    }

    /** {@code newEmail} in full: preview only, never logged ({@code toString} hides it). */
    public record Preview(UUID userId, boolean preview, String currentEmailMasked, String newEmail, boolean newEmailIsPrivateRelay,
                          int devices, long activeFamilies, List<String> linkedProviders) {

        @Override
        public String toString() {
            return "Preview[userId=" + userId + "]";
        }
    }

    public record Result(UUID userId, boolean preview, String emailMasked, Instant changedAt, int devicesDeleted,
                         long familiesRevoked, String redisCleanup, String noticeOld, String noticeNew,
                         Instant deletionLockedUntil) {
    }
}
