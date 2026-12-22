package app.sheasy.supporttools;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import io.swagger.v3.oas.annotations.Hidden;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** SUP-T6 (specs/support-tools.md §3.4). Support port only; not part of specs/api.openapi.yaml. */
@Hidden
@RestController
public class ClearPhoneController {

    private static final java.util.regex.Pattern PHONE = java.util.regex.Pattern.compile("^\\+994[0-9]{9}$");

    private final SupportPhoneService service;

    public ClearPhoneController(SupportPhoneService service) {
        this.service = service;
    }

    @PostMapping("/internal/support/v1/accounts/{userId}/clear-contact-phone")
    public Object clearContactPhone(@PathVariable @Pattern(regexp = RevokeSessionsController.USER_ID) String userId,
                                    @RequestBody @NotNull ClearPhoneRequest body,
                                    @RequestAttribute(SupportCall.ATTRIBUTE) SupportCall call) {
        // Checked here: the spec's field code is "invalid" (§3.4 rule 1), and a bean constraint on a record component
        // would be reported under the parameter name "body".
        if (body.phone() == null) {
            throw invalidPhone("required");
        }
        if (!PHONE.matcher(body.phone()).matches()) {
            throw invalidPhone("invalid");
        }
        UUID id = UUID.fromString(userId);
        return Boolean.TRUE.equals(body.confirm())
                ? service.clear(call, id, body.phone()) : service.preview(call, id, body.phone());
    }

    private static ApiException invalidPhone(String code) {
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid",
                Map.of("fields", List.of(Map.of("field", "phone", "code", code))));
    }

    /** {@code confirm} absent or {@code false} = preview (§2.4 rule 6). */
    public record ClearPhoneRequest(String phone, Boolean confirm) {
    }
}
