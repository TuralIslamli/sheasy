package app.sheasy.contract;

import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.PathItem;
import io.swagger.v3.parser.OpenAPIV3Parser;
import io.swagger.v3.parser.core.models.ParseOptions;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import org.openapitools.openapidiff.core.OpenApiCompare;
import org.openapitools.openapidiff.core.model.ChangedOpenApi;

/**
 * Compares the springdoc output (what the code implements) with specs/api.openapi.yaml (the contract):
 * <ol>
 *   <li>every implemented operation must exist in the spec with the same path template and method;</li>
 *   <li>for the implemented operations, the change spec → implementation must not be breaking (openapi-diff).</li>
 * </ol>
 * Spec operations that are not implemented yet are ignored (R1 endpoints arrive task by task).
 */
final class OpenApiContractChecker {

    private OpenApiContractChecker() {
    }

    static List<String> problems(String specContent, String generatedContent) {
        OpenAPI spec = parse(specContent, "spec");
        OpenAPI generated = parse(generatedContent, "generated");
        List<String> problems = new ArrayList<>();

        Map<String, PathItem> specPaths = spec.getPaths() == null ? Map.of() : spec.getPaths();
        Map<String, PathItem> generatedPaths = generated.getPaths() == null ? Map.of() : generated.getPaths();
        generatedPaths.forEach((path, item) -> item.readOperationsMap().keySet().forEach(method -> {
            PathItem specItem = specPaths.get(path);
            if (specItem == null || !specItem.readOperationsMap().containsKey(method)) {
                problems.add("Undocumented operation: " + method + " " + path);
            }
        }));

        // Keep only implemented operations of the spec, then diff old = spec, new = implementation.
        if (spec.getPaths() != null) {
            Iterator<Map.Entry<String, PathItem>> it = spec.getPaths().entrySet().iterator();
            while (it.hasNext()) {
                Map.Entry<String, PathItem> entry = it.next();
                PathItem implemented = generatedPaths.get(entry.getKey());
                for (PathItem.HttpMethod method : new ArrayList<>(entry.getValue().readOperationsMap().keySet())) {
                    if (implemented == null || !implemented.readOperationsMap().containsKey(method)) {
                        entry.getValue().operation(method, null);
                    }
                }
                if (entry.getValue().readOperationsMap().isEmpty()) {
                    it.remove();
                }
            }
        }
        ChangedOpenApi diff = OpenApiCompare.fromSpecifications(spec, generated);
        if (diff.isIncompatible()) {
            diff.getChangedOperations().stream()
                    .filter(operation -> operation.isIncompatible())
                    .forEach(operation -> problems.add("Breaking change: " + operation.getHttpMethod() + " " + operation.getPathUrl()));
            if (problems.isEmpty()) {
                problems.add("Breaking change in components or security");
            }
        }
        return problems;
    }

    private static OpenAPI parse(String content, String name) {
        ParseOptions options = new ParseOptions();
        options.setResolve(true);
        OpenAPI api = new OpenAPIV3Parser().readContents(content, null, options).getOpenAPI();
        if (api == null) {
            throw new IllegalArgumentException("Cannot parse " + name + " OpenAPI document");
        }
        return api;
    }
}
