package app.sheasy.common.error;

import app.sheasy.common.web.RequestContext;
import io.swagger.v3.oas.annotations.Hidden;
import jakarta.servlet.RequestDispatcher;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.boot.web.servlet.error.ErrorController;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Replaces Spring Boot's {@code /error} page, so errors raised outside controllers (servlet container, filters)
 * also return {@link ErrorResponse}.
 */
@Hidden
@RestController
public class ApiErrorController implements ErrorController {

    @RequestMapping("/error")
    ResponseEntity<ErrorResponse> error(HttpServletRequest request) {
        Object statusAttribute = request.getAttribute(RequestDispatcher.ERROR_STATUS_CODE);
        HttpStatus status = statusAttribute instanceof Integer value && HttpStatus.resolve(value) != null
                ? HttpStatus.valueOf(value) : HttpStatus.INTERNAL_SERVER_ERROR;
        // 405 is reported as 404 (no METHOD_NOT_ALLOWED code in the spec); other 4xx (e.g. 403, 413) keep their status
        // with VALIDATION_ERROR instead of being turned into 500 (Leyla AUTH-00 review п.6).
        ErrorCode code;
        HttpStatus responseStatus = status;
        if (status == HttpStatus.UNAUTHORIZED) {
            code = ErrorCode.UNAUTHORIZED;
        } else if (status == HttpStatus.NOT_FOUND || status == HttpStatus.METHOD_NOT_ALLOWED) {
            code = ErrorCode.NOT_FOUND;
            responseStatus = HttpStatus.NOT_FOUND;
        } else if (status == HttpStatus.TOO_MANY_REQUESTS) {
            code = ErrorCode.RATE_LIMITED;
        } else if (status.is4xxClientError()) {
            code = ErrorCode.VALIDATION_ERROR;
        } else {
            code = ErrorCode.INTERNAL_ERROR;
            responseStatus = HttpStatus.INTERNAL_SERVER_ERROR;
        }
        return ResponseEntity.status(responseStatus).contentType(MediaType.APPLICATION_JSON)
                .body(new ErrorResponse(code.name(), responseStatus.getReasonPhrase(), null, RequestContext.traceId(request)));
    }
}
