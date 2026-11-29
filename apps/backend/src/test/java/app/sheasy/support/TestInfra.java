package app.sheasy.support;

import org.springframework.test.context.DynamicPropertyRegistry;

/**
 * PostgreSQL 16 + Redis for integration tests.
 * <ul>
 *   <li>Default ({@code SHEASY_TEST_INFRA} unset or {@code testcontainers}): Testcontainers, needs Docker (CI).</li>
 *   <li>{@code SHEASY_TEST_INFRA=local}: already running services from {@code TEST_DB_URL}, {@code TEST_DB_USER},
 *       {@code TEST_DB_PASSWORD}, {@code TEST_REDIS_URL} (no Docker). The database must be empty or migrated by Flyway.</li>
 * </ul>
 * Each variable can also be passed as a JVM system property of the same name.
 */
public final class TestInfra {

    private TestInfra() {
    }

    public static boolean local() {
        return "local".equalsIgnoreCase(setting("SHEASY_TEST_INFRA", "testcontainers"));
    }

    public static String dbUrl() {
        return local() ? required("TEST_DB_URL") : Containers.POSTGRES.getJdbcUrl();
    }

    public static String dbUser() {
        return local() ? required("TEST_DB_USER") : Containers.POSTGRES.getUsername();
    }

    public static String dbPassword() {
        return local() ? required("TEST_DB_PASSWORD") : Containers.POSTGRES.getPassword();
    }

    public static String redisUrl() {
        return local() ? required("TEST_REDIS_URL")
                : "redis://" + Containers.REDIS.getHost() + ":" + Containers.REDIS.getMappedPort(6379);
    }

    public static void register(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", TestInfra::dbUrl);
        registry.add("spring.datasource.username", TestInfra::dbUser);
        registry.add("spring.datasource.password", TestInfra::dbPassword);
        registry.add("spring.data.redis.url", TestInfra::redisUrl);
    }

    private static String setting(String name, String fallback) {
        String value = System.getProperty(name, System.getenv(name));
        return value == null || value.isBlank() ? fallback : value;
    }

    private static String required(String name) {
        String value = setting(name, null);
        if (value == null) {
            throw new IllegalStateException(name + " is required when SHEASY_TEST_INFRA=local");
        }
        return value;
    }

    /** Loaded (and Docker touched) only in Testcontainers mode. */
    private static final class Containers {
        @SuppressWarnings("resource")
        static final org.testcontainers.containers.PostgreSQLContainer<?> POSTGRES =
                new org.testcontainers.containers.PostgreSQLContainer<>("postgres:16-alpine");
        @SuppressWarnings("resource")
        static final org.testcontainers.containers.GenericContainer<?> REDIS =
                new org.testcontainers.containers.GenericContainer<>("redis:7-alpine").withExposedPorts(6379);

        static {
            POSTGRES.start();
            REDIS.start();
        }
    }
}
