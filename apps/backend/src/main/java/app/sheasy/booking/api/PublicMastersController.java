package app.sheasy.booking.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.booking.SlotEngine;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.profile.ProfileService;
import app.sheasy.profile.PublicProfile;
import app.sheasy.profile.SlugService;
import app.sheasy.services.ServiceCatalogService;
import app.sheasy.services.ServiceView;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.enums.ParameterIn;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirements;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * {@code GET /v1/public/masters/{slug}} and {@code …/slots} (BOOKING-01). No authentication; limits in
 * {@link app.sheasy.booking.PublicGetLimit}. Never returns the master phone, client or appointment data, day-off dates,
 * labels or the reason a time is not free.
 */
@Tag(name = "PublicBooking")
@RestController
public class PublicMastersController {

    private static final String JSON = MediaType.APPLICATION_JSON_VALUE;
    private static final int MAX_RANGE_DAYS = 6;

    private final SlugService slugs;
    private final ProfileService profiles;
    private final ServiceCatalogService services;
    private final SlotEngine engine;
    private final Clock clock;
    private final boolean captchaEnabled;

    public PublicMastersController(SlugService slugs, ProfileService profiles, ServiceCatalogService services, SlotEngine engine,
                                   Clock clock, @Value("${sheasy.booking.captcha-enabled}") boolean captchaEnabled) {
        this.slugs = slugs;
        this.profiles = profiles;
        this.services = services;
        this.engine = engine;
        this.clock = clock;
        this.captchaEnabled = captchaEnabled;
    }

    @Operation(operationId = "getPublicMaster", summary = "Public master page data", parameters = @Parameter(
            name = "X-Internal-Key", in = ParameterIn.HEADER, required = false, schema = @Schema(type = "string"),
            description = "Server-side web secret `WEB_INTERNAL_KEY`. Missing or wrong → normal per-IP limit, no error."))
    @SecurityRequirements
    @ApiResponse(responseCode = "200", description = "OK", content = @Content(mediaType = JSON, schema = @Schema(implementation = PublicMaster.class)))
    @ApiResponse(responseCode = "404", description = "MASTER_NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/public/masters/{slug}", produces = JSON)
    public ResponseEntity<PublicMaster> master(@PathVariable("slug") String slug) {
        UUID businessId = slugs.resolve(slug);
        PublicProfile profile = profiles.publicProfile(businessId);
        List<PublicService> list = profile.bookingAvailable()
                ? services.list(businessId, true).stream().filter(ServiceView::isPublic).map(PublicService::of).toList() : List.of();
        return ResponseEntity.ok().cacheControl(CacheControl.maxAge(Duration.ofSeconds(60)).cachePublic())
                .body(PublicMaster.of(profile, captchaEnabled, list));
    }

    @Operation(operationId = "getPublicSlots", summary = "Free start times for a service in a local date range")
    @SecurityRequirements
    @ApiResponse(responseCode = "200", description = "One entry per date in range (also dates without slots)",
            content = @Content(mediaType = JSON, schema = @Schema(implementation = PublicSlotsResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR (past from, to < from, range > 7 dates)",
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = "MASTER_NOT_FOUND | SERVICE_NOT_FOUND", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "BOOKING_UNAVAILABLE", content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = JSON, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/public/masters/{slug}/slots", produces = JSON)
    public ResponseEntity<PublicSlotsResponse> slots(
            @PathVariable("slug") String slug,
            @RequestParam("serviceId") UUID serviceId,
            @Parameter(description = "Local date ≥ today.")
            @RequestParam("from") @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @Parameter(description = "Local date, inclusive; `to - from` ≤ 6 days (max 7 dates per call).")
            @RequestParam("to") @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        Instant now = clock.instant();
        validate(from, to, SlotEngine.today(now));
        UUID businessId = slugs.resolve(slug);
        PublicProfile profile = profiles.publicProfile(businessId);
        if (!profile.bookingAvailable()) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BOOKING_UNAVAILABLE, "Online booking is unavailable");
        }
        ServiceView service = services.find(businessId, serviceId).filter(ServiceView::isPublic)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.SERVICE_NOT_FOUND, "Service not found"));
        var free = engine.freeSlots(businessId, service.durationMinutes(), profile.bufferMinutes(), from, to, now);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(PublicSlotsResponse.of(serviceId, SlotEngine.horizonEnd(now), free));
    }

    /** Rule 5. A date must be an RFC 3339 full-date (4-digit year), so no date arithmetic gets near LocalDate.MAX. */
    private static void validate(LocalDate from, LocalDate to, LocalDate today) {
        if (from.getYear() > 9999) {
            throw FieldErrors.invalid("from", "format");
        }
        if (to.getYear() > 9999 || to.getYear() < 0) {
            throw FieldErrors.invalid("to", "format");
        }
        if (from.isBefore(today)) {
            throw FieldErrors.invalid("from", "min");
        }
        if (to.isBefore(from)) {
            throw FieldErrors.invalid("to", "min");
        }
        if (ChronoUnit.DAYS.between(from, to) > MAX_RANGE_DAYS) {
            throw FieldErrors.invalid("to", "max");
        }
    }
}
