package app.sheasy.auth.api;

import app.sheasy.auth.AuthProperties;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ErrorResponse;
import app.sheasy.common.ratelimit.RateLimiter;
import app.sheasy.common.web.RequestContext;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirements;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/** {@code GET /v1/public/legal} (AUTH-01 rule 18). */
@Tag(name = "Auth")
@RestController
public class LegalController {

    private final AuthProperties properties;
    private final RateLimiter rateLimiter;
    private final PiiHasher hasher;
    private final int perMinute;

    public LegalController(AuthProperties properties, RateLimiter rateLimiter, PiiHasher hasher,
                           @Value("${sheasy.public-get-per-minute}") int perMinute) {
        this.properties = properties;
        this.rateLimiter = rateLimiter;
        this.hasher = hasher;
        this.perMinute = perMinute;
    }

    @Operation(operationId = "getLegalVersions", summary = "Current versions of the Terms of Use and Privacy Policy")
    @SecurityRequirements
    @ApiResponse(responseCode = "200", description = "OK",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = LegalVersions.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED",
            headers = @Header(name = "Retry-After", description = "Seconds until the request may be retried",
                    schema = @Schema(type = "integer", minimum = "1")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE, schema = @Schema(implementation = ErrorResponse.class)))
    @GetMapping(path = "/v1/public/legal", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<LegalVersions> legal(HttpServletRequest request) {
        // L6 bucket shared by public GET routes (data-models §14 rl:public:get:{ipHash}).
        rateLimiter.enforce("rl:public:get:" + hasher.hash(RequestContext.clientIp(request)), perMinute, Duration.ofMinutes(1));
        AuthProperties.Legal legal = properties.legal();
        return ResponseEntity.ok().cacheControl(CacheControl.maxAge(Duration.ofSeconds(300)).cachePublic())
                .body(new LegalVersions(legal.termsVersion(), legal.privacyPolicyVersion()));
    }
}
