package app.sheasy.support;

import app.sheasy.auth.AccountCreationHook;
import app.sheasy.business.BusinessContext;
import app.sheasy.common.ratelimit.RateLimiter;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Test-only endpoints exercising the foundation (no business endpoints exist in AUTH-00).
 * <p>
 * {@code GET /v1/clients} and {@code GET /v1/public/masters/{slug}} stand in for the real endpoints of CLIENT-01 and
 * BOOKING-01. When those land, the context fails with an ambiguous mapping: then delete the probe mapping here and keep the
 * test pointed at the real endpoint ({@code POST /v1/auth/email/start} was removed when AUTH-01 landed).
 * <p>
 * Also provides the {@link TestClock} (primary {@code Clock}) and a switchable {@link AccountCreationHook}.
 */
@TestConfiguration
@Import({TestEndpoints.ProbeController.class, TestEndpoints.StandInController.class})
public class TestEndpoints {

    @Bean
    @Primary
    public TestClock testClock() {
        return new TestClock();
    }

    @Bean
    public SwitchableAccountCreationHook accountCreationHook() {
        return new SwitchableAccountCreationHook();
    }

    /** Runs {@link #action} (if set) between the existing-user lookup and the account insert (AUTH-01 parallel sign-up AC). */
    public static class SwitchableAccountCreationHook implements AccountCreationHook {

        private volatile Consumer<String> action;

        public void set(Consumer<String> action) {
            this.action = action;
        }

        @Override
        public void beforeCreate(String email) {
            Consumer<String> current = action;
            if (current != null) {
                current.accept(email);
            }
        }
    }

    public enum ProbeLocale { az, ru, en }

    public record ProbeRequest(
            @NotBlank String name,
            @Size(min = 2, max = 5) String code,
            @Pattern(regexp = "^\\+994[0-9]{9}$") String phoneNumber,
            @Min(1) @Max(10) Integer count,
            ProbeLocale locale) {
    }

    @RestController
    public static class ProbeController {

        private final RateLimiter rateLimiter;
        private final BusinessContext businessContext;

        public ProbeController(RateLimiter rateLimiter, BusinessContext businessContext) {
            this.rateLimiter = rateLimiter;
            this.businessContext = businessContext;
        }

        @PostMapping("/v1/test/validation")
        public ResponseEntity<Void> validation(@Valid @RequestBody ProbeRequest request) {
            return ResponseEntity.noContent().build();
        }

        @GetMapping("/v1/test/boom")
        public void boom() {
            throw new IllegalStateException("secret detail +994501234567 Aysel");
        }

        @GetMapping("/v1/test/secure")
        public Map<String, Object> secure() {
            return Map.of("ok", true);
        }

        @GetMapping("/v1/test/business")
        public Map<String, Object> business() {
            return Map.of("businessId", businessContext.currentBusinessId(), "role", businessContext.currentRole());
        }

        @GetMapping("/v1/test/time")
        public Map<String, Object> time() {
            Instant instant = Instant.parse("2026-12-01T06:30:00Z");
            return Map.of("instant", instant, "offset", OffsetDateTime.ofInstant(instant, ZoneOffset.ofHours(4)));
        }

        @GetMapping("/v1/public/test/rate-limited")
        public Map<String, Object> rateLimited(@RequestParam String key) {
            rateLimiter.enforce("test:" + key, 2, Duration.ofSeconds(60));
            return Map.of("ok", true);
        }
    }

    @RestController
    public static class StandInController {

        @GetMapping("/v1/clients")
        public List<Object> clients(@RequestParam(required = false) String query) {
            return List.of();
        }

        @GetMapping("/v1/public/masters/{slug}")
        public Map<String, Object> master(@PathVariable String slug) {
            return Map.of("slug", slug);
        }
    }
}
