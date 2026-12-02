package app.sheasy.clients;

import app.sheasy.security.JwtService;
import app.sheasy.support.IntegrationTest;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;

/** A master with a business and a token, and direct inserts of clients and appointments (APPT-01 does not exist yet). */
abstract class ClientsTestBase extends IntegrationTest {

    @Autowired
    JwtService jwtService;

    UUID business;
    String token;

    @BeforeEach
    void master() {
        UUID user = createUser();
        business = createBusiness(user);
        token = jwtService.issueAccessToken(user);
    }

    static Instant ago(Duration duration) {
        return Instant.now().truncatedTo(ChronoUnit.SECONDS).minus(duration);
    }

    UUID client(UUID owner, String name, String phone, Instant lastActivityAt) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO clients (id, business_id, name, phone_number, last_activity_at) VALUES (?, ?, ?, ?, ?)",
                id, owner, name, phone, Timestamp.from(lastActivityAt));
        return id;
    }

    UUID appointment(UUID owner, UUID client, String status, Instant startsAt, String price) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO appointments (id, business_id, client_id, service_name, duration_minutes, price_amount, "
                        + "starts_at, ends_at, status, source) VALUES (?, ?, ?, 'Manikür', 60, ?::numeric, ?, ?, ?, 'manual')",
                id, owner, client, price, Timestamp.from(startsAt), Timestamp.from(startsAt.plus(Duration.ofMinutes(60))), status);
        return id;
    }
}
