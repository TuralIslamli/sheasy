package app.sheasy.services.api;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.services.ServiceChanges;
import com.fasterxml.jackson.annotation.JsonProperty;
import io.swagger.v3.oas.annotations.media.Schema;
import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;

/**
 * Body of {@code POST} and {@code PATCH /v1/services} (SERVICE-01 rules 1–4). Properties are read as raw JSON values and
 * checked here, so a value of the wrong JSON type is {@code 400 VALIDATION_ERROR} (Jackson would otherwise coerce
 * {@code 10} to {@code "10"}, {@code "15"} to {@code 15}, {@code 15.9} to {@code 15}); the setters also record which
 * properties were sent.
 */
abstract class ServiceRequest {

    static final String MONEY = "^\\d{1,5}(\\.\\d{1,2})?$";

    private static final Pattern WHITESPACE = Pattern.compile("\\s+", Pattern.UNICODE_CHARACTER_CLASS);
    private static final Pattern PRICE = Pattern.compile(MONEY);
    private static final BigDecimal MAX_PRICE = new BigDecimal("10000");

    private final Set<String> present = new HashSet<>();
    private Object name;
    private Object durationMinutes;
    private Object priceAmount;
    private Object isActive;
    private Object publicVisible;

    @Schema(type = "string", minLength = 1, maxLength = 60, description = "Trimmed, inner whitespace collapsed; unique per master case-insensitively.")
    public Object getName() {
        return name;
    }

    public void setName(Object name) {
        this.name = name;
        present.add("name");
    }

    @Schema(type = "integer", minimum = "15", maximum = "480", multipleOf = 5)
    public Object getDurationMinutes() {
        return durationMinutes;
    }

    public void setDurationMinutes(Object durationMinutes) {
        this.durationMinutes = durationMinutes;
        present.add("durationMinutes");
    }

    @Schema(type = "string", pattern = MONEY, example = "30.00", description = "Decimal amount in AZN, 0.00–10000.00.")
    public Object getPriceAmount() {
        return priceAmount;
    }

    public void setPriceAmount(Object priceAmount) {
        this.priceAmount = priceAmount;
        present.add("priceAmount");
    }

    @JsonProperty("isActive")
    @Schema(type = "boolean", defaultValue = "true")
    public Object getIsActive() {
        return isActive;
    }

    @JsonProperty("isActive")
    public void setIsActive(Object isActive) {
        this.isActive = isActive;
        present.add("isActive");
    }

    @Schema(type = "boolean", defaultValue = "true")
    public Object getPublicVisible() {
        return publicVisible;
    }

    public void setPublicVisible(Object publicVisible) {
        this.publicVisible = publicVisible;
        present.add("publicVisible");
    }

    /**
     * @param create {@code true}: name, duration and price are required and {@code isActive} defaults to {@code true};
     *               {@code false}: at least one property must be sent and only the sent ones are checked
     * @throws ApiException {@code 400 VALIDATION_ERROR} with one {@code details.fields} entry per invalid property
     */
    ServiceChanges toChanges(boolean create) {
        List<Map<String, String>> errors = new ArrayList<>();
        if (!create && present.isEmpty()) {
            throw invalid(errors);
        }
        String validName = create || present.contains("name") ? validName(errors) : null;
        Integer validDuration = create || present.contains("durationMinutes") ? validDuration(errors) : null;
        BigDecimal validPrice = create || present.contains("priceAmount") ? validPrice(errors) : null;
        Boolean validActive = present.contains("isActive") ? validFlag(errors, "isActive", isActive) : create ? Boolean.TRUE : null;
        Boolean validVisible = present.contains("publicVisible") ? validFlag(errors, "publicVisible", publicVisible)
                : create ? Boolean.TRUE : null;
        if (!errors.isEmpty()) {
            throw invalid(errors);
        }
        return new ServiceChanges(validName, validDuration, validPrice, validActive, validVisible);
    }

    /** Collapse whitespace first, then strip: NBSP is whitespace for the regex but not for {@code strip()}. */
    private String validName(List<Map<String, String>> errors) {
        if (name == null) {
            return error(errors, "name", "required");
        }
        if (!(name instanceof String text)) {
            return error(errors, "name", "format");
        }
        String normalized = WHITESPACE.matcher(text).replaceAll(" ").strip();
        int length = normalized.codePointCount(0, normalized.length());
        if (length < 1) {
            return error(errors, "name", "too_short");
        }
        return length > 60 ? error(errors, "name", "too_long") : normalized;
    }

    private Integer validDuration(List<Map<String, String>> errors) {
        if (durationMinutes == null) {
            return error(errors, "durationMinutes", "required");
        }
        if (!(durationMinutes instanceof Integer minutes)) {
            return error(errors, "durationMinutes", "format");
        }
        if (minutes < 15) {
            return error(errors, "durationMinutes", "min");
        }
        if (minutes > 480) {
            return error(errors, "durationMinutes", "max");
        }
        return minutes % 5 == 0 ? minutes : error(errors, "durationMinutes", "format");
    }

    private BigDecimal validPrice(List<Map<String, String>> errors) {
        if (priceAmount == null) {
            return error(errors, "priceAmount", "required");
        }
        if (!(priceAmount instanceof String text) || !PRICE.matcher(text).matches()) {
            return error(errors, "priceAmount", priceAmount instanceof String ? "pattern" : "format");
        }
        BigDecimal price = new BigDecimal(text);
        return price.compareTo(MAX_PRICE) > 0 ? error(errors, "priceAmount", "max") : price.setScale(2);
    }

    private static Boolean validFlag(List<Map<String, String>> errors, String field, Object value) {
        if (value == null) {
            return error(errors, field, "required");
        }
        return value instanceof Boolean flag ? flag : error(errors, field, "format");
    }

    /** Records the error and returns {@code null}, so a validator can {@code return error(...)}. */
    private static <T> T error(List<Map<String, String>> errors, String field, String code) {
        Map<String, String> entry = new LinkedHashMap<>();
        entry.put("field", field);
        entry.put("code", code);
        errors.add(entry);
        return null;
    }

    private static ApiException invalid(List<Map<String, String>> errors) {
        Map<String, Object> details = errors.isEmpty() ? null : Map.of("fields", List.copyOf(errors));
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid", details);
    }
}
