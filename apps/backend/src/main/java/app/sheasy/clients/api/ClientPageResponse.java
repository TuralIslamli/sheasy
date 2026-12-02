package app.sheasy.clients.api;

import app.sheasy.clients.ClientView;
import app.sheasy.clients.Paged;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

/** {@code ClientPage} of specs/api.openapi.yaml 0.5.0. */
@Schema(name = "ClientPage")
public record ClientPageResponse(
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) List<ClientResponse> items,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int page,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int size,
        @Schema(requiredMode = Schema.RequiredMode.REQUIRED) int totalItems) {

    static ClientPageResponse of(Paged<ClientView> paged) {
        return new ClientPageResponse(paged.items().stream().map(ClientResponse::of).toList(), paged.page(), paged.size(),
                paged.totalItems());
    }
}
