package app.sheasy.schedule.api;

import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.schedule.WorkingHoursService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** Weekly working hours with breaks (PROFILE-03, specs/api.openapi.yaml 0.5.0 tag WorkingHours). */
@Tag(name = "WorkingHours")
@RestController
public class WorkingHoursController {

    private final WorkingHoursService service;
    private final BusinessContext business;

    public WorkingHoursController(WorkingHoursService service, BusinessContext business) {
        this.service = service;
        this.business = business;
    }

    @Operation(operationId = "getWorkingHours", summary = "Weekly working hours (always 7 weekdays)")
    @ApiResponse(responseCode = "200", description = "OK",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = WorkingHours.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/me/working-hours", produces = MediaType.APPLICATION_JSON_VALUE)
    public WorkingHours get() {
        return WorkingHours.of(service.week(business.currentBusinessId()));
    }

    @Operation(operationId = "replaceWorkingHours",
            summary = "Replace the whole weekly schedule (working hours + breaks) atomically")
    @ApiResponse(responseCode = "200", description = "Saved; returns the normalized schedule (7 weekdays, breaks sorted)",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = WorkingHours.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | WORKING_HOURS_INVALID",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PutMapping(path = "/v1/me/working-hours", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public WorkingHours replace(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                @Valid @RequestBody WorkingHours request) {
        UUID businessId = business.currentBusinessId();
        var days = WorkingHoursValidator.validate(request.days());
        service.replace(businessId, user.userId(), days);
        return WorkingHours.of(days);
    }
}
