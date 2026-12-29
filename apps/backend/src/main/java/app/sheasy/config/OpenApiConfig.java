package app.sheasy.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.media.Schema;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * springdoc output mirrors specs/api.openapi.yaml: global {@code bearerAuth}; the public operations (same allow-list as
 * {@code SecurityConfig.PUBLIC_ROUTES}) get {@code security: []}; integers carry no {@code format} (the spec has none, and
 * openapi-diff treats an added format as a change) and the meaningless {@code minLength: 0} of {@code @Size(max)} is
 * dropped. Only enabled in dev/test (contract test).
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

    @Bean
    OpenApiCustomizer schemasLikeTheSpec() {
        return openApi -> {
            if (openApi.getComponents() != null && openApi.getComponents().getSchemas() != null) {
                openApi.getComponents().getSchemas().values().forEach(OpenApiConfig::normalize);
                // CLIENT-02: springdoc drops nullable next to a $ref, the spec wraps the $ref in allOf.
                for (String name : List.of("Appointment", "ScheduleConflict")) {
                    openApi.getComponents().getSchemas().computeIfPresent(name, (key, schema) -> schema.addProperty("client",
                            new Schema<>().addAllOfItem(new Schema<>().$ref("#/components/schemas/ClientRef")).nullable(true)
                                    .description("null when the client was deleted (CLIENT-02).")));
                }
            }
        };
    }

    @SuppressWarnings("rawtypes")
    private static void normalize(Schema schema) {
        if (schema == null) {
            return;
        }
        if ("integer".equals(schema.getType())) {
            schema.setFormat(null);
        }
        if (schema.getMinLength() != null && schema.getMinLength() == 0) {
            schema.setMinLength(null);
        }
        if (schema.getProperties() != null) {
            for (Object property : schema.getProperties().values()) {
                normalize((Schema) property);
            }
        }
        normalize(schema.getItems());
    }
}
