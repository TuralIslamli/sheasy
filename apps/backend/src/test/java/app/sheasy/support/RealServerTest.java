package app.sheasy.support;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * Full application on the real embedded Tomcat (random port) for what MockMvc cannot show (path decoding, chunked
 * bodies). All such tests extend this class so that they share one cached context: each extra context holds its own
 * connection pool, and PostgreSQL in CI runs out of connections ("too many clients").
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
public abstract class RealServerTest {

    @Value("${local.server.port}")
    protected int port;

    @DynamicPropertySource
    static void infra(DynamicPropertyRegistry registry) {
        TestInfra.register(registry);
    }
}
