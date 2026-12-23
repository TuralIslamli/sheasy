package app.sheasy.clients.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.appointments.api.AppointmentPageResponse;
import app.sheasy.business.BusinessContext;
import app.sheasy.clients.AppointmentView;
import app.sheasy.clients.ClientService;
import app.sheasy.clients.ClientView;
import app.sheasy.clients.Paged;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.common.text.ControlCharacters;
import app.sheasy.security.AuthenticatedUser;
import app.sheasy.security.ListExportSignal;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * Clients (CLIENT-01, specs/api.openapi.yaml 0.5.0 tag Clients). The business comes from {@link BusinessContext}.
 * The query string of {@code GET /v1/clients} carries a name or a phone: it is never logged (the access log writes
 * the path only, D-48).
 */
@Tag(name = "Clients")
@RestController
public class ClientsController {

    private static final String JSON = MediaType.APPLICATION_JSON_VALUE;

    private final ClientService service;
    private final BusinessContext business;
    private final ListExportSignal exportSignal;

    public ClientsController(ClientService service, BusinessContext business, ListExportSignal exportSignal) {
        this.service = service;
        this.business = business;
        this.exportSignal = exportSignal;
    }

    @Operation(operationId = "listClients", summary = "List clients (auto-created from appointments), sorted by lastActivityAt desc",
            description = "No limit on the number of clients (D-45).")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = ClientPageResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/clients", produces = JSON)
    public ClientPageResponse list(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @Parameter(description = "1–60 chars. Substring of name (case-insensitive); if it contains ≥ 3 digits, also substring of phone digits. Contains PII: never written to access logs (D-48).")
            @RequestParam(name = "query", required = false) @Size(min = 1, max = 60) String query,
            @Parameter(schema = @Schema(type = "integer", minimum = "0")) @RequestParam(name = "page", required = false) @Min(0) Integer page,
            @Parameter(schema = @Schema(type = "integer", minimum = "1", maximum = "100", defaultValue = "20"))
            @RequestParam(name = "size", required = false, defaultValue = "20") @Min(1) @Max(100) int size) {
        if (query != null && ControlCharacters.present(query)) {
            throw FieldErrors.invalid("query", "pattern"); // TECH-10: U+0000 in the search was a 500
        }
        Paged<ClientView> clients = service.list(business.currentBusinessId(), query, page == null ? 0 : page, size);
        exportSignal.record(user.userId(), clients.items().size());
        return ClientPageResponse.of(clients);
    }

    @Operation(operationId = "getClient", summary = "Get one client")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = ClientResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/clients/{clientId}", produces = JSON)
    public ClientResponse get(@PathVariable("clientId") UUID clientId) {
        return ClientResponse.of(service.get(business.currentBusinessId(), clientId));
    }

    @Operation(operationId = "updateClient", summary = "Edit client name, phone, notes")
    @ApiResponse(responseCode = "200", description = "Updated", content = @Content(mediaType = JSON, schema = @Schema(implementation = ClientResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "CLIENT_PHONE_EXISTS (details.clientId of the other client)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @PatchMapping(path = "/v1/clients/{clientId}", consumes = JSON, produces = JSON)
    public ClientResponse update(@PathVariable("clientId") UUID clientId, @RequestBody UpdateClientRequest request) {
        return ClientResponse.of(service.update(business.currentBusinessId(), clientId, request.toChanges()));
    }

    @Operation(operationId = "deleteClient", summary = "Permanently delete a client")
    @ApiResponse(responseCode = "204", description = "Deleted")
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "CLIENT_HAS_APPOINTMENTS (a scheduled appointment with startsAt > now; no details)", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @DeleteMapping("/v1/clients/{clientId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user, @PathVariable("clientId") UUID clientId) {
        service.delete(business.currentBusinessId(), user.userId(), clientId);
    }

    @Operation(operationId = "listClientAppointments", summary = "Appointment history of a client, sorted by startsAt desc")
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = AppointmentPageResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/clients/{clientId}/appointments", produces = JSON)
    public AppointmentPageResponse appointments(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @PathVariable("clientId") UUID clientId,
            @Parameter(schema = @Schema(type = "integer", minimum = "0")) @RequestParam(name = "page", required = false) @Min(0) Integer page,
            @Parameter(schema = @Schema(type = "integer", minimum = "1", maximum = "100", defaultValue = "20"))
            @RequestParam(name = "size", required = false, defaultValue = "20") @Min(1) @Max(100) int size) {
        Paged<AppointmentView> appointments = service.appointments(business.currentBusinessId(), clientId, page == null ? 0 : page, size);
        exportSignal.record(user.userId(), appointments.items().size());
        return AppointmentPageResponse.of(appointments);
    }
}
