package app.sheasy.support;

import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** Full application context on the {@code test} profile with real PostgreSQL and Redis ({@link TestInfra}). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
public abstract class InfraTest {

    @DynamicPropertySource
    static void infra(DynamicPropertyRegistry registry) {
        TestInfra.register(registry);
    }
}
