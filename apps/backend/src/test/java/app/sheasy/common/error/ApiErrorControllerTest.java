package app.sheasy.common.error;

import static org.assertj.core.api.Assertions.assertThat;

import jakarta.servlet.RequestDispatcher;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;

/** Container-level errors (forwarded to /error) keep a meaningful status; only 5xx become INTERNAL_ERROR. */
class ApiErrorControllerTest {

    @ParameterizedTest
    @CsvSource({
            "400, 400, VALIDATION_ERROR",
            "401, 401, UNAUTHORIZED",
            "403, 403, VALIDATION_ERROR",
            "404, 404, NOT_FOUND",
            "405, 404, NOT_FOUND",
            "413, 413, VALIDATION_ERROR",
            "429, 429, RATE_LIMITED",
            "500, 500, INTERNAL_ERROR",
            "503, 500, INTERNAL_ERROR"
    })
    void mapsContainerStatus(int containerStatus, int expectedStatus, String expectedCode) {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/error");
        request.setAttribute(RequestDispatcher.ERROR_STATUS_CODE, containerStatus);

        ResponseEntity<ErrorResponse> response = new ApiErrorController().error(request);

        assertThat(response.getStatusCode().value()).isEqualTo(expectedStatus);
        assertThat(response.getBody().code()).isEqualTo(expectedCode);
        assertThat(response.getBody().traceId()).matches("^[0-9a-f]{32}$");
    }

    @ParameterizedTest
    @CsvSource({"-1", "999"})
    void unknownStatusIsInternalError(int containerStatus) {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/error");
        request.setAttribute(RequestDispatcher.ERROR_STATUS_CODE, containerStatus);
        assertThat(new ApiErrorController().error(request).getBody().code()).isEqualTo("INTERNAL_ERROR");
    }
}
