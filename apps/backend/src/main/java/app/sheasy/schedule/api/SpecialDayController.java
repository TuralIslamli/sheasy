package app.sheasy.schedule.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.schedule.SpecialDayService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Validator;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Special hours of one date (FB-10, specs/api.openapi.yaml 0.9.0 tag Schedule). */
@Tag(name = "Schedule")
@RestController
public class SpecialDayController {

    private static final String JSON = MediaType.APPLICATION_JSON_VALUE;

    private final SpecialDayService service;
    private final BusinessContext business;
    private final Validator validator;

    public SpecialDayController(SpecialDayService service, BusinessContext business, Validator validator) {
        this.service = service;
        this.business = business;
        this.validator = validator;
    }

    @Operation(operationId = "listSpecialDays", summary = "Current and future special days (date ≥ today), sorted by date asc")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = SpecialDayResponse.ListResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/me/special-days", produces = JSON)
    public SpecialDayResponse.ListResponse list() {
        return new SpecialDayResponse.ListResponse(
                service.list(business.currentBusinessId()).stream().map(SpecialDayResponse::of).toList());
    }

    @Operation(operationId = "putSpecialDay", summary = "Set the special hours of one date (create or replace)")
    @ApiResponse(responseCode = "200", description = "Saved; breaks sorted by start", content = @Content(mediaType = JSON, schema = @Schema(implementation = SpecialDayResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR (date: format | min | max; body: required | pattern) | WORKING_HOURS_INVALID",
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "DAY_OFF_OVERLAP (details.conflictingDayOffId)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PutMapping(path = "/v1/me/special-days/{date}", consumes = JSON, produces = JSON)
    public SpecialDayResponse put(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                  @Parameter(schema = @Schema(type = "string", format = "date")) @PathVariable("date") String date,
                                  @RequestBody SpecialDayRequest request) {
        LocalDate localDate = parse(date);
        service.checkDate(localDate);
        request.checkShape(validator);
        var hours = WorkingHoursValidator.validateHours(localDate.getDayOfWeek().getValue(), request.start(), request.end(),
                request.breaks());
        return SpecialDayResponse.of(service.put(business.currentBusinessId(), user.userId(), localDate, hours));
    }

    @Operation(operationId = "deleteSpecialDay", summary = "Remove the special hours of a date; the weekly hours apply again")
    @ApiResponse(responseCode = "204", description = "Deleted")
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR (date format)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @DeleteMapping("/v1/me/special-days/{date}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@Parameter(schema = @Schema(type = "string", format = "date")) @PathVariable("date") String date) {
        service.delete(business.currentBusinessId(), parse(date));
    }

    /** Strict {@code YYYY-MM-DD}; {@code LocalDate.parse} alone also accepts {@code +12345-01-01}, which PostgreSQL may not. */
    private static LocalDate parse(String date) {
        try {
            if (date.length() == 10) {
                return LocalDate.parse(date);
            }
        } catch (DateTimeParseException e) {
            // reported below
        }
        throw FieldErrors.invalid("date", "format");
    }
}
