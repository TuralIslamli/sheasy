package app.sheasy.supporttools;

import io.swagger.v3.oas.annotations.Hidden;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** SUP-T3 (specs/support-tools.md §3.3). Support port only; not part of specs/api.openapi.yaml. */
@Hidden
@RestController
public class ChangeEmailController {

    private final SupportEmailService service;

    public ChangeEmailController(SupportEmailService service) {
        this.service = service;
    }

    @PostMapping("/internal/support/v1/accounts/{userId}/change-email")
    public Object changeEmail(@PathVariable @Pattern(regexp = RevokeSessionsController.USER_ID) String userId,
                              @RequestBody @Valid @NotNull ChangeEmailRequest body,
                              @RequestAttribute(SupportCall.ATTRIBUTE) SupportCall call) {
        return service.changeEmail(call, UUID.fromString(userId), body.newEmail(), Boolean.TRUE.equals(body.confirm()));
    }

    /** {@code confirm} absent or {@code false} = preview (§2.4 rule 6). {@code toString} hides the address. */
    public record ChangeEmailRequest(String newEmail, Boolean confirm) {

        @Override
        public String toString() {
            return "ChangeEmailRequest[confirm=" + confirm + "]";
        }
    }
}
