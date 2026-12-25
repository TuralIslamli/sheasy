package app.sheasy.profile;

import app.sheasy.auth.AppLocale;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import java.sql.Array;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

/** SQL for {@code users}, {@code auth_identities} and {@code businesses} (data-models §1–§3) plus the readiness inputs. */
@Repository
class ProfileRepository {

    private static final String BUSINESS_COLUMNS = "SELECT display_name, contact_phone, sectors, slug, slug_customized, "
            + "timezone, booking_enabled, buffer_minutes, subscription_tier, onboarding_completed_at, "
            + "address, address_visibility FROM businesses WHERE id = ?";

    private static final RowMapper<MeView.Business> BUSINESS = (rs, row) -> new MeView.Business(
            rs.getString("display_name"), rs.getString("contact_phone"), sectors(rs.getArray("sectors")), rs.getString("slug"),
            rs.getBoolean("slug_customized"), rs.getString("timezone"), rs.getBoolean("booking_enabled"),
            rs.getInt("buffer_minutes"), rs.getString("subscription_tier"), instant(rs.getObject("onboarding_completed_at", OffsetDateTime.class)),
            rs.getString("address"), rs.getString("address_visibility"));

    private final JdbcTemplate jdbc;

    ProfileRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** @throws ApiException 401 when the user no longer exists (like a deleted account) */
    MeView.Account findAccount(UUID userId) {
        return jdbc.query("SELECT email, email_is_private_relay, locale, created_at FROM users WHERE id = ?",
                        (rs, row) -> new MeView.Account(userId, rs.getString("email"), rs.getBoolean("email_is_private_relay"),
                                AppLocale.valueOf(rs.getString("locale")), instant(rs.getObject("created_at", OffsetDateTime.class))),
                        userId).stream().findFirst()
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, ErrorCode.UNAUTHORIZED, "Authentication required"));
    }

    /** {@code email} always, plus the linked providers, in declaration order of {@link SignInMethod}. */
    List<SignInMethod> findSignInMethods(UUID userId) {
        Set<SignInMethod> methods = EnumSet.of(SignInMethod.email);
        jdbc.query("SELECT provider FROM auth_identities WHERE user_id = ?",
                (rs, row) -> methods.add(SignInMethod.valueOf(rs.getString("provider"))), userId);
        return List.copyOf(methods);
    }

    MeView.Business findBusiness(UUID businessId) {
        return jdbc.queryForObject(BUSINESS_COLUMNS, BUSINESS, businessId);
    }

    /** Reads the business under the per-business lock (released at the end of the surrounding transaction). */
    MeView.Business lockBusiness(UUID businessId) {
        return jdbc.queryForObject(BUSINESS_COLUMNS + " FOR UPDATE", BUSINESS, businessId);
    }

    /** Appointments created through the public page, any status (BOOK-03, D-95). */
    long countOnlineBookings(UUID businessId) {
        return jdbc.queryForObject("SELECT count(*) FROM appointments WHERE business_id = ? AND source = 'online'", Long.class, businessId);
    }

    /** At least one active, publicly visible, not deleted service (data-models §7, D-107). */
    boolean hasActiveService(UUID businessId) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM services WHERE business_id = ? AND is_active AND public_visible AND deleted_at IS NULL)",
                Boolean.class, businessId));
    }

    /** A {@code working_days} row exists for at least one weekday (a missing weekday = non-working, data-models §6.1). */
    boolean hasWorkingDay(UUID businessId) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM working_days WHERE business_id = ?)", Boolean.class, businessId));
    }

    void updateLocale(UUID userId, AppLocale locale, Instant now) {
        jdbc.update("UPDATE users SET locale = ?, updated_at = ? WHERE id = ?", locale.name(), Timestamp.from(now), userId);
    }

    void updateBusiness(UUID businessId, String displayName, String contactPhone, String address, String addressVisibility,
                        List<Sector> sectors, boolean bookingEnabled,
                        int bufferMinutes, Instant onboardingCompletedAt, Instant now) {
        String[] sectorNames = sectors.stream().map(Sector::name).toArray(String[]::new);
        jdbc.update(connection -> {
            var statement = connection.prepareStatement("UPDATE businesses SET display_name = ?, contact_phone = ?, "
                    + "sectors = ?, booking_enabled = ?, buffer_minutes = ?, onboarding_completed_at = ?, updated_at = ?, "
                    + "address = ?, address_visibility = ? WHERE id = ?");
            statement.setString(1, displayName);
            statement.setString(2, contactPhone);
            statement.setArray(3, connection.createArrayOf("varchar", sectorNames));
            statement.setBoolean(4, bookingEnabled);
            statement.setInt(5, bufferMinutes);
            statement.setTimestamp(6, onboardingCompletedAt == null ? null : Timestamp.from(onboardingCompletedAt));
            statement.setTimestamp(7, Timestamp.from(now));
            statement.setString(8, address);
            statement.setString(9, addressVisibility);
            statement.setObject(10, businessId);
            return statement;
        });
    }

    private static List<Sector> sectors(Array array) throws SQLException {
        List<Sector> sectors = new ArrayList<>();
        for (Object value : (Object[]) array.getArray()) {
            sectors.add(Sector.valueOf((String) value));
        }
        return List.copyOf(sectors);
    }

    private static Instant instant(OffsetDateTime value) {
        return value == null ? null : value.toInstant();
    }
}
