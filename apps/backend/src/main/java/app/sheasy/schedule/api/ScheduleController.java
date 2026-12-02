package app.sheasy.schedule.api;

import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.schedule.DayOffService;
import app.sheasy.schedule.ScheduleConflictService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.time.LocalDate;
import java.util.UUID;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * Days off and schedule conflicts (PROFILE-05, specs/api.openapi.yaml 0.5.0 tag Schedule). The business comes from
 * {@link BusinessContext}, never from the request. Labels and conflict items (client data) are never logged.
 */
@Tag(name = "Schedule")
@RestController
public class ScheduleController {

    private static final String JSON = MediaType.APPLICATION_JSON_VALUE;

    private final DayOffService daysOff;
    private final ScheduleConflictService conflicts;
    private final BusinessContext business;

    public ScheduleController(DayOffService daysOff, ScheduleConflictService conflicts, BusinessContext business) {
        this.daysOff = daysOff;
        this.conflicts = conflicts;
        this.business = business;
    }

    @Operation(operationId = "listDaysOff", summary = "Current and future days off (endDate ≥ today), sorted by startDate asc")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = DayOffResponse.ListResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/me/days-off", produces = JSON)
    public DayOffResponse.ListResponse list() {
        return new DayOffResponse.ListResponse(daysOff.list(business.currentBusinessId()).stream().map(DayOffResponse::of).toList());
    }

    @Operation(operationId = "createDayOff", summary = "Add a day off (single date or inclusive date range)")
    @ApiResponse(responseCode = "201", description = "Created", content = @Content(mediaType = JSON, schema = @Schema(implementation = DayOffResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | DAY_OFF_INVALID (details.reason = start_in_past | end_before_start | too_long | beyond_horizon)",
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "DAY_OFF_OVERLAP (details.conflictingDayOffId)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "422", description = "DAY_OFF_LIMIT (100 current or future ranges)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/me/days-off", consumes = JSON, produces = JSON)
    @ResponseStatus(HttpStatus.CREATED)
    public DayOffResponse create(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                 @RequestBody CreateDayOffRequest request) {
        var values = request.toChanges(true);
        return DayOffResponse.of(daysOff.create(business.currentBusinessId(), user.userId(), values));
    }

    @Operation(operationId = "updateDayOff", summary = "Change dates or label of a current or future day off")
    @ApiResponse(responseCode = "200", description = "Updated", content = @Content(mediaType = JSON, schema = @Schema(implementation = DayOffResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | DAY_OFF_INVALID (details.reason as in create)",
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "DAY_OFF_OVERLAP (details.conflictingDayOffId)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PatchMapping(path = "/v1/me/days-off/{dayOffId}", consumes = JSON, produces = JSON)
    public DayOffResponse update(@PathVariable("dayOffId") UUID dayOffId, @RequestBody UpdateDayOffRequest request) {
        var values = request.toChanges(false);
        return DayOffResponse.of(daysOff.update(business.currentBusinessId(), dayOffId, values));
    }

    @Operation(operationId = "deleteDayOff", summary = "Delete a current or future day off (also an ongoing one)")
    @ApiResponse(responseCode = "204", description = "Deleted")
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @DeleteMapping("/v1/me/days-off/{dayOffId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable("dayOffId") UUID dayOffId) {
        daysOff.delete(business.currentBusinessId(), dayOffId);
    }

    @Operation(operationId = "listScheduleConflicts", summary = "Future scheduled appointments that fall outside the current schedule")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = ScheduleConflictsResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/me/schedule-conflicts", produces = JSON)
    public ResponseEntity<ScheduleConflictsResponse> conflicts(
            @Parameter(description = "Local date, default today; must be ≥ today.")
            @RequestParam(name = "from", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @Parameter(description = "Local date inclusive, default today + 365; `to ≥ from`, `to − from ≤ 365`.")
            @RequestParam(name = "to", required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(ScheduleConflictsResponse.of(conflicts.conflicts(business.currentBusinessId(), from, to)));
    }
}
