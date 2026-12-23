package app.sheasy.booking;

import app.sheasy.auth.AuthLimits;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;

/**
 * Limits L1–L5 and L7 of public booking (release-1 §6.13) from configuration (TECH-137). As in {@link AuthLimits}, each
 * is an environment variable with a default in application.yml, and a value that is not an integer ≥ 1 fails startup
 * with the name of the variable. L7 must be lower than L5, or one network could close a master's whole day.
 */
@Component
class BookingLimits {

    final int l1PhoneMasterFuture;
    final int l2PhoneDaily;
    final int l3DeviceDaily;
    final int l4IpHourly;
    final int l4IpDaily;
    final int l5MasterDaily;
    final int l7IpMasterDaily;

    BookingLimits(Environment environment) {
        l1PhoneMasterFuture = read(environment, "BOOKING_PHONE_MASTER_FUTURE", "phone-master-future");
        l2PhoneDaily = read(environment, "BOOKING_PHONE_DAILY", "phone-daily");
        l3DeviceDaily = read(environment, "BOOKING_DEVICE_DAILY", "device-daily");
        l4IpHourly = read(environment, "BOOKING_IP_HOURLY", "ip-hourly");
        l4IpDaily = read(environment, "BOOKING_IP_DAILY", "ip-daily");
        l5MasterDaily = read(environment, "BOOKING_MASTER_DAILY", "master-daily");
        l7IpMasterDaily = read(environment, "BOOKING_IP_MASTER_DAILY", "ip-master-daily");
        if (l7IpMasterDaily >= l5MasterDaily) {
            throw new IllegalStateException("BOOKING_IP_MASTER_DAILY must be lower than BOOKING_MASTER_DAILY");
        }
    }

    private static int read(Environment environment, String variable, String property) {
        return AuthLimits.parse(variable, environment.getProperty("sheasy.booking-limits." + property));
    }
}
