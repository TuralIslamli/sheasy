package app.sheasy;

import java.util.TimeZone;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;
import org.springframework.scheduling.annotation.EnableScheduling;

// No in-memory user and no "generated security password" log line: authentication is JWT only (AUTH-00, QA D-1).
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@ConfigurationPropertiesScan
@EnableScheduling
public class SheasyApplication {

    public static void main(String[] args) {
        // All instants are UTC; local (Asia/Baku) computations use the businessZone bean explicitly.
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
        SpringApplication.run(SheasyApplication.class, args);
    }
}
