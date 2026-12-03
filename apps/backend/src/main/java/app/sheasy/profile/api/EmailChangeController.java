package app.sheasy.profile.api;

import app.sheasy.auth.EmailChangeService;
import app.sheasy.auth.EmailCodeService;
import app.sheasy.auth.SessionService;
import app.sheasy.auth.api.AuthTokensResponse;
import app.sheasy.auth.api.OtpChallengeResponse;
import app.sheasy.business.BusinessContext;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.common.web.RequestContext;
import app.sheasy.profile.ProfileService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** Change of the account email in three steps (AUTH-03, specs/api.openapi.yaml 0.5.0 tag Profile). */
@Tag(name = "Profile")
@RestController
public class EmailChangeController {

    private final EmailChangeService service;
    private final ProfileService profile;
    private final BusinessContext business;
    private final String webDomain;

    public EmailChangeController(EmailChangeService service, ProfileService profile, BusinessContext business,
                                 @Value("${sheasy.web-domain}") String webDomain) {
        this.service = service;
        this.profile = profile;
        this.business = business;
        this.webDomain = webDomain;
    }

    @Operation(operationId = "startEmailChange", summary = "Step 1 of 3: start changing the account email (code goes to the CURRENT address)")
    @ApiResponse(responseCode = "202", description = "Code sent to the current address",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = OtpChallengeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "EMAIL_TAKEN",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_RESEND_TOO_EARLY | OTP_SEND_LIMIT | OTP_ATTEMPTS_EXCEEDED | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "EMAIL_SEND_FAILED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/me/email/change", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<OtpChallengeResponse> start(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                                      @Valid @RequestBody EmailChangeRequest request, HttpServletRequest http) {
        return accepted(service.start(user.userId(), request.newEmail(), request.locale(), RequestContext.limitIp(http)));
    }

    @Operation(operationId = "verifyCurrentEmailForChange",
            summary = "Step 2 of 3: confirm the code from the current address; a code is then sent to the new address")
    @ApiResponse(responseCode = "202", description = "Current address confirmed; code sent to the new address",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = OtpChallengeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | OTP_INVALID | OTP_EXPIRED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "EMAIL_TAKEN",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_ATTEMPTS_EXCEEDED | OTP_RESEND_TOO_EARLY | OTP_SEND_LIMIT | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "EMAIL_SEND_FAILED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/me/email/verify-current", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<OtpChallengeResponse> verifyCurrent(
            @Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @Valid @RequestBody CodeConfirmRequest request, HttpServletRequest http) {
        return accepted(service.verifyCurrent(user.userId(), request.challengeId(), request.code(),
                RequestContext.limitIp(http)));
    }

    @Operation(operationId = "resendNewEmailCode", summary = "Resend the code to the new address (step 3)")
    @ApiResponse(responseCode = "202", description = "Code sent again to the new address",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = OtpChallengeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | OTP_EXPIRED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_RESEND_TOO_EARLY | OTP_SEND_LIMIT | OTP_ATTEMPTS_EXCEEDED | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "EMAIL_SEND_FAILED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/me/email/resend-new", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<OtpChallengeResponse> resendNew(
            @Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @Valid @RequestBody ChallengeRefRequest request, HttpServletRequest http) {
        return accepted(service.resendNew(user.userId(), request.challengeId(), RequestContext.limitIp(http)));
    }

    @Operation(operationId = "confirmEmailChange",
            summary = "Step 3 of 3: confirm the new email with the code; other sessions are revoked")
    @ApiResponse(responseCode = "200", description = "Email changed; other sessions revoked; new token pair for this session",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = EmailChangeConfirmResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | OTP_INVALID | OTP_EXPIRED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED | INVALID_REFRESH_TOKEN",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "EMAIL_TAKEN",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_ATTEMPTS_EXCEEDED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/me/email/confirm", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public EmailChangeConfirmResponse confirm(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                              @Valid @RequestBody EmailChangeConfirmRequest request, HttpServletRequest http) {
        SessionService.Tokens tokens = service.confirm(user.userId(), request.challengeId(), request.code(),
                request.refreshToken(), request.deviceId(), RequestContext.limitIp(http));
        return new EmailChangeConfirmResponse(
                MeResponse.of(profile.me(user.userId(), business.currentBusinessId()), webDomain), AuthTokensResponse.of(tokens));
    }

    private static ResponseEntity<OtpChallengeResponse> accepted(EmailCodeService.StartedChallenge started) {
        return ResponseEntity.status(HttpStatus.ACCEPTED).body(new OtpChallengeResponse(started.challengeId(),
                started.expiresInSeconds(), started.resendAvailableInSeconds()));
    }
}
