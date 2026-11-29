package app.sheasy.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;
import java.util.ArrayList;
import java.util.Set;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * springdoc output mirrors specs/api.openapi.yaml: global {@code bearerAuth}; the public operations (same allow-list as
 * {@code SecurityConfig.PUBLIC_ROUTES}) get {@code security: []}. Only enabled in dev/test (contract test).
 */
@Configuration
public class OpenApiConfig {

    static final Set<String> PUBLIC_AUTH_PATHS = Set.of("/v1/auth/email/start", "/v1/auth/email/verify",
            "/v1/auth/google", "/v1/auth/apple", "/v1/auth/refresh");

    @Bean
    OpenAPI sheasyOpenApi() {
        return new OpenAPI()
                .components(new Components().addSecuritySchemes("bearerAuth", new SecurityScheme()
                        .type(SecurityScheme.Type.HTTP).scheme("bearer").bearerFormat("JWT")))
                .addSecurityItem(new SecurityRequirement().addList("bearerAuth"));
    }

    @Bean
    OpenApiCustomizer publicOperationsHaveNoSecurity() {
        return openApi -> {
            if (openApi.getPaths() == null) {
                return;
            }
            openApi.getPaths().forEach((path, item) -> {
                if (path.startsWith("/v1/public/") || PUBLIC_AUTH_PATHS.contains(path)) {
                    item.readOperations().forEach(operation -> operation.setSecurity(new ArrayList<>()));
                }
            });
        };
    }
}
