package app.sheasy.appointments.api;

import app.sheasy.appointments.AppointmentService;
import app.sheasy.clients.AppointmentView;
import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.security.AuthenticatedUser;
import app.sheasy.security.ListExportSignal;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * Manual appointments (APPT-01, specs/api.openapi.yaml 0.5.0 tag Appointments). The business comes from
 * {@link BusinessContext}, never from the request. The body carries the client's name, phone and notes: nothing here logs it.
 */
@Tag(name = "Appointments")
@RestController
public class AppointmentsController {

    private static final String JSON = MediaType.APPLICATION_JSON_VALUE;

    private final AppointmentService service;
    private final BusinessContext business;
    private final Clock clock;
    private final ListExportSignal exportSignal;

    public AppointmentsController(AppointmentService service, BusinessContext business, Clock clock, ListExportSignal exportSignal) {
        this.service = service;
        this.business = business;
        this.clock = clock;
        this.exportSignal = exportSignal;
    }

    @Operation(operationId = "listAppointments", summary = "List appointments in a local date range (inclusive), sorted by startsAt asc")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = AppointmentListResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/appointments", produces = JSON)
    public AppointmentListResponse list(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @RequestParam(name = "from") @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @Parameter(description = "Inclusive; `to - from` ≤ 62 days.")
            @RequestParam(name = "to") @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @Parameter(description = "Comma-separated filter, e.g. `scheduled,completed`.")
            @RequestParam(name = "status", required = false) String status,
            @Parameter(description = "`true` → only appointments with `unseen: true` (BOOK-04). `false` or absent → no filter.",
                    schema = @Schema(type = "boolean"))
            @RequestParam(name = "unseen", required = false) String unseen) {
        List<AppointmentView> appointments = service.list(business.currentBusinessId(), from, to, status, unseen);
        exportSignal.record(user.userId(), appointments.size());
        return AppointmentListResponse.of(appointments);
    }

    @Operation(operationId = "createAppointment", summary = "Create an appointment manually (status scheduled, source manual)")
    @ApiResponse(responseCode = "201", description = "Created", content = @Content(mediaType = JSON, schema = @Schema(implementation = AppointmentResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "SERVICE_NOT_FOUND | CLIENT_NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "APPOINTMENT_OVERLAP (details.conflicts[] = {id, startsAt, endsAt}); resend with allowOverlap=true to save anyway",
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "422", description = "APPOINTMENT_LIMIT (2000 scheduled future appointments, TECH-44)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/appointments", consumes = JSON, produces = JSON)
    @ResponseStatus(HttpStatus.CREATED)
    public AppointmentResponse create(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                      @RequestBody CreateAppointmentRequest request) {
        return AppointmentResponse.of(service.create(business.currentBusinessId(), user.userId(), request.toNew(clock.instant())));
    }

    @Operation(operationId = "getAppointment", summary = "Get one appointment")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = AppointmentResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/appointments/{appointmentId}", produces = JSON)
    public AppointmentResponse get(@PathVariable("appointmentId") UUID appointmentId) {
        return AppointmentResponse.of(service.get(business.currentBusinessId(), appointmentId));
    }

    @Operation(operationId = "markAppointmentSeen", summary = "Mark an online booking as seen by the master. Idempotent, no body (BOOK-04)")
    @ApiResponse(responseCode = "204", description = "Marked, already marked, or a manual appointment (nothing changes)")
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping("/v1/appointments/{appointmentId}/seen")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void markSeen(@PathVariable("appointmentId") UUID appointmentId) {
        service.markSeen(business.currentBusinessId(), appointmentId);
    }

    @Operation(operationId = "updateAppointment", summary = "Edit a scheduled appointment")
    @ApiResponse(responseCode = "200", description = "Updated", content = @Content(mediaType = JSON, schema = @Schema(implementation = AppointmentResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND | SERVICE_NOT_FOUND | CLIENT_NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "APPOINTMENT_NOT_EDITABLE | APPOINTMENT_OVERLAP", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "422", description = "APPOINTMENT_LIMIT (a past appointment moved into the future at 2000 scheduled future appointments, TECH-44)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PatchMapping(path = "/v1/appointments/{appointmentId}", consumes = JSON, produces = JSON)
    public AppointmentResponse update(@PathVariable("appointmentId") UUID appointmentId, @RequestBody UpdateAppointmentRequest request) {
        return AppointmentResponse.of(service.update(business.currentBusinessId(), appointmentId, request.toChanges(clock.instant())));
    }

    @Operation(operationId = "changeAppointmentStatus", summary = "Change appointment status",
            description = "Allowed: scheduled→completed|no_show (only if startsAt ≤ now), scheduled→cancelled, completed↔no_show, "
                    + "completed|no_show→scheduled. cancelled is terminal. Setting the current status again returns 200 without changes. "
                    + "priceAmount (only with completed or scheduled) sets the price in the same request, also when the appointment already has this status.")
    @ApiResponse(responseCode = "200", description = "Status changed", content = @Content(mediaType = JSON, schema = @Schema(implementation = AppointmentResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "INVALID_STATUS_TRANSITION (details.from, details.to)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/appointments/{appointmentId}/status", consumes = JSON, produces = JSON)
    public AppointmentResponse changeStatus(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                            @PathVariable("appointmentId") UUID appointmentId,
                                            @Valid @RequestBody ChangeStatusRequest request) {
        return AppointmentResponse.of(service.changeStatus(business.currentBusinessId(), user.userId(), appointmentId, request.status(),
                request.validPrice()));
    }
}
