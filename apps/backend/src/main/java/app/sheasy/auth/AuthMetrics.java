package app.sheasy.auth;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.stereotype.Component;

/**
 * Auth counters (AUTH-01 rules 19, 19b). Prometheus names: {@code auth_rate_limited_total{reason}} and
 * {@code auth_code_request_total{purpose, result}}. Labels never carry an email, IP or user id.
 */
@Component
public class AuthMetrics {

    static final String RATE_LIMITED = "auth.rate.limited";
    static final String CODE_REQUEST = "auth.code.request";

    private final MeterRegistry registry;

    public AuthMetrics(ObjectProvider<MeterRegistry> registry) {
        // Without an actuator metrics registry (no exporter configured) the counters are still kept in memory.
        this.registry = registry.getIfAvailable(SimpleMeterRegistry::new);
    }

    public void rateLimited(RateLimitReason reason) {
        Counter.builder(RATE_LIMITED).tag("reason", reason.label()).register(registry).increment();
    }

    public void codeRequest(CodePurpose purpose, String result) {
        Counter.builder(CODE_REQUEST).tag("purpose", purpose.name()).tag("result", result).register(registry).increment();
    }

    public MeterRegistry registry() {
        return registry;
    }
}
