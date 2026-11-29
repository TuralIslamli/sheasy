package app.sheasy;

import java.util.TimeZone;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@SpringBootApplication
@ConfigurationPropertiesScan
public class SheasyApplication {

    public static void main(String[] args) {
        // All instants are UTC; local (Asia/Baku) computations use the businessZone bean explicitly.
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
        SpringApplication.run(SheasyApplication.class, args);
    }
}
