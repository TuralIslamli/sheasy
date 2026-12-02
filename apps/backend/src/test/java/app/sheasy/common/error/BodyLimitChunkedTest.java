package app.sheasy.common.error;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.support.ErrorResponseContract;
import app.sheasy.support.TestInfra;
import com.fasterxml.jackson.databind.JsonNode;
import java.io.ByteArrayInputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** TECH-04: a body without {@code Content-Length} (chunked) over 256 KB is rejected too. Real Tomcat: MockMvc always knows the length. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
class BodyLimitChunkedTest {

    @Value("${local.server.port}")
    int port;

    @DynamicPropertySource
    static void infra(DynamicPropertyRegistry registry) {
        TestInfra.register(registry);
    }

    @Test
    void chunkedBodyOverTheLimitIsRejected() throws Exception {
        byte[] body = ("{\"email\":\"a@example.com\",\"padding\":\"" + "x".repeat(1_100_000) + "\"}").getBytes();
        HttpResponse<String> response = HttpClient.newHttpClient().send(
                HttpRequest.newBuilder(URI.create("http://localhost:" + port + "/v1/auth/email/start"))
                        .header("Content-Type", "application/json")
                        .POST(HttpRequest.BodyPublishers.ofInputStream(() -> new ByteArrayInputStream(body))).build(),
                HttpResponse.BodyHandlers.ofString());
        assertThat(response.statusCode()).as(response.body()).isEqualTo(400);
        JsonNode json = ErrorResponseContract.assertConforms(response.body());
        assertThat(json.path("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(response.body()).doesNotContain("Exception", "jackson", "StreamConstraints", "app.sheasy", "\"trace\"", "xxxx");
    }
}
