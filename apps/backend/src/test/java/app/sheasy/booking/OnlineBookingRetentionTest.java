package app.sheasy.booking;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;

/** TECH-19: daily nulling of {@code ip_hash} / {@code device_hash} older than 90 days (data-models §10). */
class OnlineBookingRetentionTest extends BookingTestBase {

    @Autowired
    OnlineBookingRetention retention;

    Map<String, Object> row(UUID business, String phoneHash) {
        return jdbc.queryForMap("SELECT ip_hash, device_hash, client_phone_hash FROM online_bookings "
                + "WHERE business_id = ? AND client_phone_hash = ?", business, phoneHash);
    }

    @Test
    void hashesOlderThanNinetyDaysAreNulledAndNewerOnesAndThePhoneHashAreKept() {
        Master m = master();
        Instant now = clock.instant();
        Instant start = now.plus(Duration.ofDays(1));
        seed(m.business(), "phone-old", "device-old", "ip-old", now.minus(Duration.ofDays(90)).minusSeconds(60), start);
        seed(m.business(), "phone-new", "device-new", "ip-new", now.minus(Duration.ofDays(90)).plusSeconds(60), start);

        assertThat(retention.nullOldHashes()).isGreaterThanOrEqualTo(1);

        Map<String, Object> old = row(m.business(), "phone-old");
        assertThat(old.get("ip_hash")).isNull();
        assertThat(old.get("device_hash")).isNull();
        assertThat(old.get("client_phone_hash")).isEqualTo("phone-old");
        assertThat(row(m.business(), "phone-new")).containsEntry("ip_hash", "ip-new").containsEntry("device_hash", "device-new");

        // Idempotent: a second run (or a second instance) changes nothing of this master.
        retention.nullOldHashes();
        assertThat(row(m.business(), "phone-new")).containsEntry("ip_hash", "ip-new");
    }

    @Test
    void runsDailyAtNightInBaku() throws Exception {
        Scheduled scheduled = OnlineBookingRetention.class.getDeclaredMethod("nullOldHashes").getAnnotation(Scheduled.class);
        assertThat(scheduled.cron()).isEqualTo("0 30 3 * * *");
        assertThat(scheduled.zone()).isEqualTo("Asia/Baku");
    }
}
