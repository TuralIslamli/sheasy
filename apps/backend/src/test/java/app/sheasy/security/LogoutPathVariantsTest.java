package app.sheasy.security;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.TestInfra;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * Leyla TECH-01 review п.1 (б): variants of the logout path without a token are never 2xx. Runs on the real embedded
 * Tomcat (not MockMvc), because path decoding and normalization differ between the two.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
class LogoutPathVariantsTest {

    @Value("${local.server.port}")
    int port;

    @DynamicPropertySource
    static void infra(DynamicPropertyRegistry registry) {
        TestInfra.register(registry);
    }

    @ParameterizedTest
    @ValueSource(strings = {"/v1/auth/logout", "/v1/auth/logout/", "/v1/auth/LOGOUT", "/v1/auth/%6Cogout",
            "/v1/auth/%6cogout/", "/v1/auth/logout;x=1", "/v1/auth//logout", "/v1/auth/./logout", "/v1/auth/email/../logout"})
    void logoutVariantWithoutTokenIsNotSuccessful(String path) throws Exception {
        HttpResponse<String> response = HttpClient.newHttpClient().send(
                HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                        .POST(HttpRequest.BodyPublishers.noBody()).build(),
                HttpResponse.BodyHandlers.ofString());
        assertThat(response.statusCode() / 100).as("status class of %s (%s)", path, response.statusCode()).isNotEqualTo(2);
    }
}
