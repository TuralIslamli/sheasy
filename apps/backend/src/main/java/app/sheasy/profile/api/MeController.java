package app.sheasy.profile.api;

import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.profile.ProfileService;
import app.sheasy.profile.SlugService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Current master, profile and booking readiness (PROFILE-01, specs/api.openapi.yaml 0.5.0 tag Profile). There is no id in
 * any path: the user comes from the token and the business from {@link BusinessContext}.
 */
@Tag(name = "Profile")
@RestController
public class MeController {

    private final ProfileService service;
    private final SlugService slugs;
    private final BusinessContext business;
    private final String webDomain;

    public MeController(ProfileService service, SlugService slugs, BusinessContext business,
                        @Value("${sheasy.web-domain}") String webDomain) {
        this.service = service;
        this.slugs = slugs;
        this.business = business;
        this.webDomain = webDomain;
    }

    @Operation(operationId = "getMe", summary = "Current master account, profile and booking readiness")
    @ApiResponse(responseCode = "200", description = "OK",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = MeResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/me", produces = MediaType.APPLICATION_JSON_VALUE)
    public MeResponse get(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user) {
        return MeResponse.of(service.me(user.userId(), business.currentBusinessId()), webDomain);
    }

    @Operation(operationId = "updateMe", summary = "Update account settings (language)")
    @ApiResponse(responseCode = "200", description = "Updated",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = MeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PatchMapping(path = "/v1/me", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    public MeResponse update(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                             @Valid @RequestBody UpdateMeRequest request) {
        var locale = request.requireLocale();
        return MeResponse.of(service.updateLocale(user.userId(), business.currentBusinessId(), locale), webDomain);
    }

    @Operation(operationId = "updateProfile", summary = "Update master profile (onboarding and settings)")
    @ApiResponse(responseCode = "200", description = "Updated",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = MeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PatchMapping(path = "/v1/me/profile", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    public MeResponse updateProfile(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                    @Valid @RequestBody UpdateProfileRequest request) {
        var changes = request.toChanges();
        return MeResponse.of(service.updateProfile(user.userId(), business.currentBusinessId(), changes), webDomain);
    }

    @Operation(operationId = "changeSlug", summary = "Change the public slug",
            description = "Max 3 manual changes per rolling 30 days. Old slugs keep resolving (redirect) and are never given to anyone else.")
    @ApiResponse(responseCode = "200", description = "Changed (or unchanged if equal to current)",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = MeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | SLUG_INVALID | SLUG_RESERVED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "SLUG_TAKEN",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "SLUG_CHANGE_LIMIT",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PutMapping(path = "/v1/me/profile/slug", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    public MeResponse changeSlug(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                 @RequestBody ChangeSlugRequest request) {
        String slug = request.requireSlug();
        var businessId = business.currentBusinessId();
        slugs.change(user.userId(), businessId, slug);
        return MeResponse.of(service.me(user.userId(), businessId), webDomain);
    }

    @Operation(operationId = "checkSlugAvailability", summary = "Check whether a slug can be taken by the current master",
            description = "Rate limit 30 requests per minute per user. The current slug of the caller is reported as available.")
    @ApiResponse(responseCode = "200", description = "Result",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = SlugAvailabilityResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/me/profile/slug-availability", produces = MediaType.APPLICATION_JSON_VALUE)
    public SlugAvailabilityResponse slugAvailability(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @Parameter(schema = @Schema(type = "string", minLength = 1, maxLength = 30)) @RequestParam(name = "slug") String slug) {
        String normalized = SlugService.normalize(slug);
        return SlugAvailabilityResponse.of(normalized, slugs.check(user.userId(), business.currentBusinessId(), normalized));
    }
}
