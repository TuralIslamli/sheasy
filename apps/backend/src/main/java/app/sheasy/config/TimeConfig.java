package app.sheasy.config;

import java.time.Clock;
import java.time.ZoneId;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class TimeConfig {

    /** Master timezone for local dates and times (R1: always Asia/Baku). */
    public static final ZoneId BUSINESS_ZONE = ZoneId.of("Asia/Baku");

    @Bean
    public ZoneId businessZone() {
        return BUSINESS_ZONE;
    }

    @Bean
    public Clock clock() {
        return Clock.systemUTC();
    }
}
