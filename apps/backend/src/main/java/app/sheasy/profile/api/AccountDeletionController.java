package app.sheasy.profile.api;

import app.sheasy.auth.AccountDeletionService;
import app.sheasy.auth.EmailCodeService;
import app.sheasy.auth.api.OtpChallengeResponse;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.common.web.RequestContext;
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
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/** Permanent account deletion (PROFILE-04, specs/api.openapi.yaml 0.5.0 tag Profile). */
@Tag(name = "Profile")
@RestController
public class AccountDeletionController {

    private final AccountDeletionService service;

    public AccountDeletionController(AccountDeletionService service) {
        this.service = service;
    }

    @Operation(operationId = "requestDeletionCode", summary = "Send a code to the account email to confirm account deletion")
    @ApiResponse(responseCode = "202", description = "Code sent",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = OtpChallengeResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "DELETE_LOCKED_RECENT_EMAIL_CHANGE (details.lockedUntil)",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_RESEND_TOO_EARLY | OTP_SEND_LIMIT | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "EMAIL_SEND_FAILED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @PostMapping(path = "/v1/me/deletion-code", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<OtpChallengeResponse> requestCode(
            @Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
            @Valid @RequestBody LocaleRequest request, HttpServletRequest http) {
        EmailCodeService.StartedChallenge started = service.requestCode(user.userId(), request.locale(),
                RequestContext.limitIp(http));
        return ResponseEntity.status(HttpStatus.ACCEPTED).body(new OtpChallengeResponse(started.challengeId(),
                started.expiresInSeconds(), started.resendAvailableInSeconds()));
    }

    @Operation(operationId = "deleteMe", summary = "Permanently delete the account and all its data")
    @io.swagger.v3.oas.annotations.parameters.RequestBody(required = true, content = @Content(
            mediaType = MediaType.APPLICATION_JSON_VALUE,
            schema = @Schema(oneOf = {DeleteAccountByCodeRequest.class, DeleteAccountByAppleRequest.class})))
    @ApiResponse(responseCode = "204", description = "Deleted; all sessions revoked")
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR | OTP_INVALID | OTP_EXPIRED | REAUTH_FAILED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "DELETE_LOCKED_RECENT_EMAIL_CHANGE (details.lockedUntil)",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "OTP_ATTEMPTS_EXCEEDED | RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "PROVIDER_UNAVAILABLE",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @DeleteMapping(path = "/v1/me", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Void> delete(@Parameter(hidden = true) @AuthenticationPrincipal AuthenticatedUser user,
                                       @RequestBody(required = false) Map<String, Object> body, HttpServletRequest http) {
        String ip = RequestContext.limitIp(http);
        switch (DeleteAccountRequests.parse(body)) {
            case DeleteAccountByCodeRequest code -> service.deleteByCode(user.userId(), code.challengeId(), code.code(), ip);
            case DeleteAccountByAppleRequest apple -> service.deleteByApple(user.userId(), apple.appleIdentityToken(),
                    apple.authorizationCode(), apple.rawNonce(), ip);
            default -> throw new IllegalStateException();
        }
        return ResponseEntity.noContent().build();
    }
}
