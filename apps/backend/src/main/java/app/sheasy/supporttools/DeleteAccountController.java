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

/** SUP-T4 (specs/support-tools.md §3.5). Support port only; not part of specs/api.openapi.yaml. */
@Hidden
@RestController
public class DeleteAccountController {

    private final SupportDeletionService service;

    public DeleteAccountController(SupportDeletionService service) {
        this.service = service;
    }

    @PostMapping("/internal/support/v1/accounts/{userId}/delete")
    public Object delete(@PathVariable @Pattern(regexp = RevokeSessionsController.USER_ID) String userId,
                         @RequestBody @Valid @NotNull RevokeSessionsController.ConfirmRequest body,
                         @RequestAttribute(SupportCall.ATTRIBUTE) SupportCall call) {
        return service.delete(call, UUID.fromString(userId), Boolean.TRUE.equals(body.confirm()));
    }
}
