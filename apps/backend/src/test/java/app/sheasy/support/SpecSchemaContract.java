package app.sheasy.support;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * Validates a response body against a component schema of specs/api.openapi.yaml (subset of OpenAPI 3.0 used by the
 * spec: {@code $ref}, {@code allOf}, {@code type}, {@code required}, {@code properties}, {@code nullable},
 * {@code enum}, {@code pattern}, {@code format: uuid}, {@code items}). Fields not declared in the schema fail: the
 * implementation must not send undocumented fields.
 */
public final class SpecSchemaContract {

    private static final ObjectMapper JSON = new ObjectMapper();

    private SpecSchemaContract() {
    }

    /** Validates {@code body} against {@code #/components/schemas/<schemaName>} and returns the parsed body. */
    public static JsonNode assertConforms(String schemaName, String body) {
        return assertConforms(ErrorResponseContract.spec(), schemaName, body);
    }

    static JsonNode assertConforms(JsonNode spec, String schemaName, String body) {
        JsonNode json;
        try {
            json = JSON.readTree(body);
        } catch (IOException e) {
            throw new AssertionError("Body is not JSON: " + body, e);
        }
        JsonNode schema = spec.path("components").path("schemas").path(schemaName);
        assertThat(schema.isMissingNode()).as("schema %s exists in the spec", schemaName).isFalse();
        List<String> problems = new ArrayList<>();
        check(spec, schema, json, schemaName, problems);
        assertThat(problems).as("%s against %s", body, schemaName).isEmpty();
        return json;
    }

    private static void check(JsonNode spec, JsonNode schema, JsonNode value, String path, List<String> problems) {
        schema = resolve(spec, schema);
        if (value.isNull()) {
            if (!schema.path("nullable").asBoolean(false)) {
                problems.add(path + " is null but not nullable");
            }
            return;
        }
        if (schema.has("allOf")) {
            if (value.isObject()) {
                checkObject(spec, flatten(spec, schema), value, path, problems);
            } else {
                // allOf around a scalar, e.g. a nullable $ref: the value must satisfy every part.
                schema.path("allOf").forEach(part -> check(spec, part, value, path, problems));
            }
            return;
        }
        String type = schema.path("type").asText();
        switch (type) {
            case "object" -> checkObject(spec, flatten(spec, schema), value, path, problems);
            case "array" -> {
                if (!value.isArray()) {
                    problems.add(path + " is not an array");
                    return;
                }
                for (int i = 0; i < value.size(); i++) {
                    check(spec, schema.path("items"), value.get(i), path + "[" + i + "]", problems);
                }
            }
            case "string" -> {
                if (!value.isTextual()) {
                    problems.add(path + " is not a string");
                    return;
                }
                checkString(schema, value.asText(), path, problems);
            }
            case "integer" -> {
                if (!value.isIntegralNumber()) {
                    problems.add(path + " is not an integer");
                }
            }
            case "number" -> {
                if (!value.isNumber()) {
                    problems.add(path + " is not a number");
                }
            }
            case "boolean" -> {
                if (!value.isBoolean()) {
                    problems.add(path + " is not a boolean");
                }
            }
            default -> {
                // Schema without a type accepts any value.
            }
        }
        if (schema.has("enum")) {
            boolean listed = false;
            for (JsonNode allowed : schema.path("enum")) {
                listed |= allowed.equals(value);
            }
            if (!listed) {
                problems.add(path + " = " + value + " is not in " + schema.path("enum"));
            }
        }
    }

    private static void checkString(JsonNode schema, String value, String path, List<String> problems) {
        if (schema.has("pattern") && !Pattern.compile(schema.path("pattern").asText()).matcher(value).find()) {
            problems.add(path + " = '" + value + "' does not match " + schema.path("pattern").asText());
        }
        if ("uuid".equals(schema.path("format").asText())) {
            try {
                UUID.fromString(value);
            } catch (IllegalArgumentException e) {
                problems.add(path + " is not a uuid");
            }
        }
    }

    private record ObjectShape(Set<String> required, Map<String, JsonNode> properties) {
    }

    private static void checkObject(JsonNode spec, ObjectShape shape, JsonNode value, String path,
            List<String> problems) {
        if (!value.isObject()) {
            problems.add(path + " is not an object");
            return;
        }
        for (String required : shape.required()) {
            if (!value.has(required)) {
                problems.add(path + "." + required + " is required");
            }
        }
        Iterator<Map.Entry<String, JsonNode>> fields = value.fields();
        while (fields.hasNext()) {
            Map.Entry<String, JsonNode> field = fields.next();
            JsonNode property = shape.properties().get(field.getKey());
            if (property == null) {
                problems.add(path + "." + field.getKey() + " is not declared in the spec");
            } else {
                check(spec, property, field.getValue(), path + "." + field.getKey(), problems);
            }
        }
    }

    /** Merges {@code allOf} parts (and a plain object schema) into one set of required fields and properties. */
    private static ObjectShape flatten(JsonNode spec, JsonNode schema) {
        Set<String> required = new HashSet<>();
        Map<String, JsonNode> properties = new java.util.LinkedHashMap<>();
        collect(spec, schema, required, properties);
        return new ObjectShape(required, properties);
    }

    private static void collect(JsonNode spec, JsonNode schema, Set<String> required, Map<String, JsonNode> properties) {
        schema = resolve(spec, schema);
        schema.path("allOf").forEach(part -> collect(spec, part, required, properties));
        schema.path("required").forEach(name -> required.add(name.asText()));
        schema.path("properties").fields().forEachRemaining(entry -> properties.put(entry.getKey(), entry.getValue()));
    }

    private static JsonNode resolve(JsonNode spec, JsonNode schema) {
        while (schema.has("$ref")) {
            String ref = schema.path("$ref").asText();
            assertThat(ref).as("local $ref").startsWith("#/");
            schema = spec.at(ref.substring(1));
            assertThat(schema.isMissingNode()).as("$ref %s resolves", ref).isFalse();
        }
        return schema;
    }
}
