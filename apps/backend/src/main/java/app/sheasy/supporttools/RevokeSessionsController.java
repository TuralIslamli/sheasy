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

/** SUP-T2 (specs/support-tools.md §3.2). Support port only; not part of specs/api.openapi.yaml. */
@Hidden
@RestController
public class RevokeSessionsController {

    /** UUIDv4, lower-case (§2.4 rule 8, §2.5). */
    static final String USER_ID = "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$";

    private final SupportSessionService service;

    public RevokeSessionsController(SupportSessionService service) {
        this.service = service;
    }

    @PostMapping("/internal/support/v1/accounts/{userId}/revoke-sessions")
    public Object revokeSessions(@PathVariable @Pattern(regexp = USER_ID) String userId,
                                 @RequestBody @Valid @NotNull ConfirmRequest body,
                                 @RequestAttribute(SupportCall.ATTRIBUTE) SupportCall call) {
        UUID id = UUID.fromString(userId);
        return Boolean.TRUE.equals(body.confirm()) ? service.revoke(call, id) : service.preview(call, id);
    }

    /** {@code confirm} absent or {@code false} = preview (§2.4 rule 6). */
    public record ConfirmRequest(Boolean confirm) {
    }
}
