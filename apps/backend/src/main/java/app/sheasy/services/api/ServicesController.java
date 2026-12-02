package app.sheasy.services.api;

import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.security.AuthenticatedUser;
import app.sheasy.services.ServiceCatalogService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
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

/** Services with prices (SERVICE-01, specs/api.openapi.yaml 0.5.0 tag Services). The business comes from {@link BusinessContext}. */
@Tag(name = "Services")
@RestController
public class ServicesController {

    private final ServiceCatalogService service;
    private final BusinessContext business;

    public ServicesController(ServiceCatalogService service, BusinessContext business) {
        this.service = service;
        this.business = business;
    }

    @Operation(operationId = "listServices", summary = "List non-deleted services of the master (sorted by createdAt asc)")
    @ApiResponse(responseCode = "200", description = "OK",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ServiceListResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/services", produces = MediaType.APPLICATION_JSON_VALUE)
    public ServiceListResponse list(
            @Parameter(description = "If `true`, only active services. Default: all non-deleted.") @RequestParam(name = "active", required = false) Boolean active) {
        return new ServiceListResponse(service.list(business.currentBusinessId(), Boolean.TRUE.equals(active)).stream()
                .map(ServiceResponse::of).toList());
    }

    @Operation(operationId = "createService", summary = "Create a service", description = "No limit on the number of services (D-45).")
    @ApiResponse(responseCode = "201", description = "Created",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ServiceResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "SERVICE_NAME_EXISTS",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/services", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    public ServiceResponse create(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                  @RequestBody CreateServiceRequest request) {
        var values = request.toChanges(true);
        return ServiceResponse.of(service.create(business.currentBusinessId(), user.userId(), values));
    }

    @Operation(operationId = "updateService", summary = "Update a service (does not change existing appointments)")
    @ApiResponse(responseCode = "200", description = "Updated",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ServiceResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "SERVICE_NAME_EXISTS",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PatchMapping(path = "/v1/services/{serviceId}", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    public ServiceResponse update(@PathVariable("serviceId") UUID serviceId, @RequestBody UpdateServiceRequest request) {
        var values = request.toChanges(false);
        return ServiceResponse.of(service.update(business.currentBusinessId(), serviceId, values));
    }

    @Operation(operationId = "deleteService", summary = "Soft-delete a service")
    @ApiResponse(responseCode = "204", description = "Deleted")
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "NOT_FOUND",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @DeleteMapping("/v1/services/{serviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable("serviceId") UUID serviceId) {
        service.delete(business.currentBusinessId(), serviceId);
    }
}
