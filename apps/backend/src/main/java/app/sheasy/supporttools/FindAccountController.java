package app.sheasy.supporttools;

import io.swagger.v3.oas.annotations.Hidden;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import java.time.OffsetDateTime;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** SUP-T1 (specs/support-tools.md §3.1). Support port only; not part of specs/api.openapi.yaml. */
@Hidden
@RestController
public class FindAccountController {

    private final SupportSearchService service;

    public FindAccountController(SupportSearchService service) {
        this.service = service;
    }

    @PostMapping("/internal/support/v1/accounts/search")
    public SupportSearchService.Result search(@RequestBody @Valid @NotNull SearchRequest body,
                                              @RequestAttribute(SupportCall.ATTRIBUTE) SupportCall call) {
        return service.search(call, body);
    }

    public enum Mode {
        email, slug, phone, masked
    }

    /** Which fields must be present depends on {@code mode}; checked by {@link SupportSearchService}. */
    public record SearchRequest(@NotNull Mode mode, String email, String slug, String phone, String firstChar,
                                String domain, OffsetDateTime changedFrom, OffsetDateTime changedTo) {

        @Override
        public String toString() {
            return "SearchRequest[mode=" + mode + "]"; // search values are PII
        }
    }
}
