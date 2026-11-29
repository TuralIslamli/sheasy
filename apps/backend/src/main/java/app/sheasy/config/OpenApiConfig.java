package app.sheasy.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * springdoc output mirrors specs/api.openapi.yaml: global {@code bearerAuth}; public operations declare
 * {@code @SecurityRequirements} (empty), like {@code security: []} in the spec. Only enabled in dev/test.
 */
@Configuration
public class OpenApiConfig {

    @Bean
    OpenAPI sheasyOpenApi() {
        return new OpenAPI()
                .components(new Components().addSecuritySchemes("bearerAuth", new SecurityScheme()
                        .type(SecurityScheme.Type.HTTP).scheme("bearer").bearerFormat("JWT")))
                .addSecurityItem(new SecurityRequirement().addList("bearerAuth"));
    }
}
