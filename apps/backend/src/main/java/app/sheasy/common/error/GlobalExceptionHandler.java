package app.sheasy.common.error;

import app.sheasy.common.logging.SafeThrowable;
import app.sheasy.common.ratelimit.RateLimitExceededException;
import app.sheasy.common.web.RequestContext;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.ConstraintViolation;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.MessageSourceResolvable;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.validation.method.ParameterErrors;
import org.springframework.web.HttpMediaTypeException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingRequestHeaderException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.servlet.NoHandlerFoundException;
import org.springframework.web.servlet.resource.NoResourceFoundException;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.DatabindException;
import tools.jackson.databind.exc.InvalidFormatException;

/**
 * Maps every exception to {@link ErrorResponse} (AUTH-00 rules 1, 2, 4). Never returns stack traces,
 * exception classes or exception messages; logs never contain exception messages ({@link SafeThrowable}).
 * The content type is fixed to JSON, so the error body is written even when {@code Accept} excludes JSON (e.g. 406).
 */
@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    @ExceptionHandler(ApiException.class)
    ResponseEntity<ErrorResponse> handleApi(ApiException ex, HttpServletRequest request) {
        ResponseEntity.BodyBuilder builder = ResponseEntity.status(ex.status()).contentType(MediaType.APPLICATION_JSON);
        if (ex instanceof RateLimitExceededException rateLimited) {
            builder.header(HttpHeaders.RETRY_AFTER, Long.toString(rateLimited.retryAfterSeconds()));
        }
        return builder.body(new ErrorResponse(ex.code().name(), ex.getMessage(), ex.details(), RequestContext.traceId(request)));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    ResponseEntity<ErrorResponse> handleBodyValidation(MethodArgumentNotValidException ex, HttpServletRequest request) {
        List<Map<String, String>> fields = new ArrayList<>();
        for (FieldError error : ex.getBindingResult().getFieldErrors()) {
            fields.add(field(error.getField(), fieldCode(error)));
        }
        ex.getBindingResult().getGlobalErrors().forEach(error -> fields.add(field(error.getObjectName(), "format")));
        return validation(request, fields);
    }

    @ExceptionHandler(HandlerMethodValidationException.class)
    ResponseEntity<ErrorResponse> handleParameterValidation(HandlerMethodValidationException ex, HttpServletRequest request) {
        List<Map<String, String>> fields = new ArrayList<>();
        ex.getParameterValidationResults().forEach(result -> {
            // A @Valid body validated together with a constrained parameter: report its fields, not the parameter name.
            if (result instanceof ParameterErrors errors) {
                errors.getFieldErrors().forEach(error -> fields.add(field(error.getField(), fieldCode(error))));
                errors.getGlobalErrors().forEach(error -> fields.add(field(error.getObjectName(), "format")));
                return;
            }
            String name = result.getMethodParameter().getParameterName();
            for (MessageSourceResolvable error : result.getResolvableErrors()) {
                fields.add(field(name, constraintCode(lastCode(error), error.getArguments(), result.getArgument())));
            }
        });
        return validation(request, fields);
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    ResponseEntity<ErrorResponse> handleUnreadable(HttpMessageNotReadableException ex, HttpServletRequest request) {
        // Malformed JSON or a value of the wrong type. The exception message may contain body fragments: not used.
        if (ex.getCause() instanceof DatabindException mapping && !mapping.getPath().isEmpty()) {
            String code = mapping instanceof InvalidFormatException invalid && invalid.getTargetType() != null
                    && invalid.getTargetType().isEnum() ? "enum" : "format";
            return validation(request, List.of(field(jsonPath(mapping), code)));
        }
        return validation(request, null);
    }

    @ExceptionHandler(MissingServletRequestParameterException.class)
    ResponseEntity<ErrorResponse> handleMissingParameter(MissingServletRequestParameterException ex, HttpServletRequest request) {
        return validation(request, List.of(field(ex.getParameterName(), "required")));
    }

    @ExceptionHandler(MissingRequestHeaderException.class)
    ResponseEntity<ErrorResponse> handleMissingHeader(MissingRequestHeaderException ex, HttpServletRequest request) {
        return validation(request, List.of(field(ex.getHeaderName(), "required")));
    }

    @ExceptionHandler(MethodArgumentTypeMismatchException.class)
    ResponseEntity<ErrorResponse> handleTypeMismatch(MethodArgumentTypeMismatchException ex, HttpServletRequest request) {
        Class<?> type = ex.getRequiredType();
        return validation(request, List.of(field(ex.getName(), type != null && type.isEnum() ? "enum" : "format")));
    }

    @ExceptionHandler(HttpMediaTypeException.class)
    ResponseEntity<ErrorResponse> handleMediaType(HttpMediaTypeException ex, HttpServletRequest request) {
        return validation(request, null);
    }

    @ExceptionHandler({NoHandlerFoundException.class, NoResourceFoundException.class,
            HttpRequestMethodNotSupportedException.class})
    ResponseEntity<ErrorResponse> handleNotFound(Exception ex, HttpServletRequest request) {
        return error(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Resource not found", request);
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<ErrorResponse> handleUnexpected(Exception ex, HttpServletRequest request) {
        log.error("Unhandled exception: {}", SafeThrowable.describe(ex));
        return error(HttpStatus.INTERNAL_SERVER_ERROR, ErrorCode.INTERNAL_ERROR, "Internal error", request);
    }

    private static ResponseEntity<ErrorResponse> validation(HttpServletRequest request, List<Map<String, String>> fields) {
        Map<String, Object> details = fields == null || fields.isEmpty() ? null : Map.of("fields", fields);
        return ResponseEntity.badRequest().contentType(MediaType.APPLICATION_JSON).body(new ErrorResponse(
                ErrorCode.VALIDATION_ERROR.name(), "Request is invalid", details, RequestContext.traceId(request)));
    }

    private static ResponseEntity<ErrorResponse> error(HttpStatus status, ErrorCode code, String message,
                                                       HttpServletRequest request) {
        return ResponseEntity.status(status).contentType(MediaType.APPLICATION_JSON).body(new ErrorResponse(code.name(), message, null, RequestContext.traceId(request)));
    }

    private static Map<String, String> field(String name, String code) {
        Map<String, String> field = new LinkedHashMap<>();
        field.put("field", name);
        field.put("code", code);
        return field;
    }

    private static String fieldCode(FieldError error) {
        if (error.isBindingFailure()) {
            return "format";
        }
        try {
            ConstraintViolation<?> violation = error.unwrap(ConstraintViolation.class);
            Object min = violation.getConstraintDescriptor().getAttributes().get("min");
            String annotation = violation.getConstraintDescriptor().getAnnotation().annotationType().getSimpleName();
            return constraintCode(annotation, min == null ? null : new Object[] {null, null, min}, error.getRejectedValue());
        } catch (IllegalArgumentException notAViolation) {
            return constraintCode(error.getCode(), error.getArguments(), error.getRejectedValue());
        }
    }

    /**
     * Annotation name → spec code {@code required, too_short, too_long, pattern, min, max, enum, format}.
     * For {@code @Size} Spring passes attributes sorted by name: {@code [field, max, min]}.
     */
    static String constraintCode(String annotation, Object[] arguments, Object rejectedValue) {
        if (annotation == null) {
            return "format";
        }
        return switch (annotation) {
            case "NotNull", "NotBlank", "NotEmpty" -> "required";
            case "Size" -> isShorterThanMin(arguments, rejectedValue) ? "too_short" : "too_long";
            case "Pattern" -> "pattern";
            case "Min", "DecimalMin", "Positive", "PositiveOrZero" -> "min";
            case "Max", "DecimalMax", "Negative", "NegativeOrZero" -> "max";
            default -> "format";
        };
    }

    private static boolean isShorterThanMin(Object[] arguments, Object value) {
        if (arguments == null || arguments.length < 3 || !(arguments[2] instanceof Number min)) {
            return false;
        }
        int length;
        if (value instanceof CharSequence text) {
            length = text.length();
        } else if (value instanceof Collection<?> collection) {
            length = collection.size();
        } else if (value instanceof Map<?, ?> map) {
            length = map.size();
        } else {
            return false;
        }
        return length < min.intValue();
    }

    private static String lastCode(MessageSourceResolvable error) {
        String[] codes = error.getCodes();
        return codes == null || codes.length == 0 ? null : codes[codes.length - 1];
    }

    private static String jsonPath(DatabindException ex) {
        StringBuilder path = new StringBuilder();
        for (JacksonException.Reference ref : ex.getPath()) {
            if (ref.getPropertyName() != null) {
                if (!path.isEmpty()) {
                    path.append('.');
                }
                path.append(ref.getPropertyName());
            } else if (ref.getIndex() >= 0) {
                path.append('[').append(ref.getIndex()).append(']');
            }
        }
        return path.toString();
    }
}
