package app.sheasy.supporttools;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.logging.PiiMasker;
import app.sheasy.user.UserRepository;
import java.sql.Timestamp;
import java.time.Clock;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * SUP-T6 {@code clear-phone} (specs/support-tools.md §3.4): removes the business contact phone, only when the operator
 * names the current one. {@code booking_enabled} is not touched. Change and audit row in one transaction.
 */
@Service
public class SupportPhoneService {

    static final String ACTION = "clear_phone";

    private final SupportActionLog actions;
    private final UserRepository users;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate transactions;
    private final Clock clock;

    public SupportPhoneService(SupportActionLog actions, UserRepository users, JdbcTemplate jdbc,
                               TransactionTemplate transactions, Clock clock) {
        this.actions = actions;
        this.users = users;
        this.jdbc = jdbc;
        this.transactions = transactions;
        this.clock = clock;
    }

    public Preview preview(SupportCall call, UUID userId, String phone) {
        Business business = check(call, userId, phone);
        actions.record(call, ACTION, userId, "preview");
        return new Preview(userId, business.id(), true, PiiMasker.maskPhone(phone), business.bookingEnabled());
    }

    public Result clear(SupportCall call, UUID userId, String phone) {
        UUID businessId = check(call, userId, phone).id();
        boolean cleared = transactions.execute(status -> {
            // The phone in WHERE: a change since the check above updates no row (§3.4 rule 6).
            if (jdbc.update("UPDATE businesses SET contact_phone = NULL, updated_at = ? WHERE id = ? AND contact_phone = ?",
                    Timestamp.from(clock.instant()), businessId, phone) == 0) {
                return false;
            }
            actions.record(call, ACTION, userId, "ok");
            return true;
        });
        if (!cleared) {
            throw mismatch(call, userId);
        }
        return new Result(userId, businessId, false, false);
    }

    private Business check(SupportCall call, UUID userId, String phone) {
        if (!users.existsById(userId)) {
            throw refuse(call, userId, HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Account not found");
        }
        Business business = jdbc.query("SELECT b.id, b.contact_phone, b.booking_enabled FROM business_members m "
                        + "JOIN businesses b ON b.id = m.business_id WHERE m.user_id = ? AND m.role = 'owner'",
                (rs, row) -> new Business(rs.getObject("id", UUID.class), rs.getString("contact_phone"),
                        rs.getBoolean("booking_enabled")), userId).stream().findFirst().orElse(null);
        if (business == null || business.contactPhone() == null) {
            throw refuse(call, userId, HttpStatus.CONFLICT, ErrorCode.NO_CONTACT_PHONE, "No contact phone to remove");
        }
        if (!business.contactPhone().equals(phone)) {
            throw mismatch(call, userId);
        }
        return business;
    }

    private ApiException mismatch(SupportCall call, UUID userId) {
        return refuse(call, userId, HttpStatus.CONFLICT, ErrorCode.PHONE_MISMATCH,
                "Phone does not match the account's contact phone");
    }

    /** Own transaction (autocommit): the refusal is recorded, nothing else changes (§5.3 rule 3). */
    private ApiException refuse(SupportCall call, UUID userId, HttpStatus status, ErrorCode code, String message) {
        actions.record(call, ACTION, userId, code.name());
        return new ApiException(status, code, message);
    }

    private record Business(UUID id, String contactPhone, boolean bookingEnabled) {
    }

    public record Preview(UUID userId, UUID businessId, boolean preview, String contactPhoneMasked, boolean bookingEnabled) {
    }

    public record Result(UUID userId, UUID businessId, boolean preview, boolean bookingAvailable) {
    }
}
