package app.sheasy.auth.api;

import app.sheasy.auth.EmailCodeService;
import app.sheasy.auth.EmailSignInService;
import app.sheasy.auth.LogoutAllService;
import app.sheasy.auth.SessionService;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.common.web.RequestContext;
import app.sheasy.devices.DeviceService;
import app.sheasy.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.Parameter;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirements;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** Sign-in by email code, refresh and logout (AUTH-01, specs/api.openapi.yaml 0.5.0 tag Auth). */
@Tag(name = "Auth")
@RestController
public class AuthController {

    private final EmailCodeService codes;
    private final EmailSignInService signIn;
    private final SessionService sessions;
    private final DeviceService devices;
    private final LogoutAllService logoutAll;

    public AuthController(EmailCodeService codes, EmailSignInService signIn, SessionService sessions, DeviceService devices,
                          LogoutAllService logoutAll) {
        this.logoutAll = logoutAll;
        this.codes = codes;
        this.signIn = signIn;
        this.sessions = sessions;
        this.devices = devices;
    }

    @Operation(operationId = "startEmailSignIn", summary = "Send a 6-digit sign-in code to an email")
    @SecurityRequirements
    @ApiResponse(responseCode = "202", description = "Code sent",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = OtpChallengeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_RESEND_TOO_EARLY | OTP_SEND_LIMIT | OTP_ATTEMPTS_EXCEEDED | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "EMAIL_SEND_FAILED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/auth/email/start", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<OtpChallengeResponse> start(@Valid @RequestBody EmailStartRequest request,
                                                      HttpServletRequest http) {
        EmailCodeService.StartedChallenge started = codes.startSignIn(request.email(), request.locale(),
                RequestContext.limitIp(http));
        return ResponseEntity.status(HttpStatus.ACCEPTED).body(new OtpChallengeResponse(started.challengeId(),
                started.expiresInSeconds(), started.resendAvailableInSeconds()));
    }

    @Operation(operationId = "verifyEmailSignIn", summary = "Verify the email code; signs in or creates the account")
    @SecurityRequirements
    @ApiResponse(responseCode = "200", description = "Signed in (or account created and signed in)",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = AuthSessionResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | OTP_INVALID | OTP_EXPIRED | LEGAL_VERSION_MISMATCH",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_ATTEMPTS_EXCEEDED | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/auth/email/verify", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public AuthSessionResponse verify(@Valid @RequestBody EmailVerifyRequest request, HttpServletRequest http) {
        EmailSignInService.Result result = signIn.verify(request.challengeId(), request.code(), request.locale(),
                request.acceptedTermsVersion(), request.acceptedPrivacyPolicyVersion(), RequestContext.limitIp(http));
        return AuthSessionResponse.of(result.tokens(), result.isNewUser());
    }

    @Operation(operationId = "refresh", summary = "Rotate refresh token and get a new access token")
    @SecurityRequirements
    @ApiResponse(responseCode = "200", description = "Token refreshed",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = AuthTokensResponse.class)))
    @ApiResponse(responseCode = "401", description = "INVALID_REFRESH_TOKEN",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/auth/refresh", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public AuthTokensResponse refresh(@Valid @RequestBody RefreshRequest request) {
        return AuthTokensResponse.of(sessions.refresh(request.refreshToken()));
    }

    @Operation(operationId = "logout", summary = "Revoke the current session")
    @ApiResponse(responseCode = "204", description = "Logged out")
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED (missing/invalid/expired access token)",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/auth/logout", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Void> logout(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                       @Valid @RequestBody LogoutRequest request) {
        sessions.revoke(user.userId(), request.refreshToken());
        if (request.deviceId() != null) {
            devices.delete(user.userId(), request.deviceId());
        }
        return ResponseEntity.noContent().build();
    }

    @Operation(operationId = "logoutAll", summary = "Log out on all devices (revoke every session of the caller)")
    @ApiResponse(responseCode = "204", description = "All sessions and devices of the user revoked")
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/auth/logout-all", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Void> logoutAll(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user) {
        logoutAll.logoutAll(user.userId());
        return ResponseEntity.noContent().build();
    }
}
