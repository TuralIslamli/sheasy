package app.sheasy.support;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.dataformat.yaml.YAMLFactory;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.Iterator;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Checks error bodies against {@code components.schemas.ErrorResponse} of specs/api.openapi.yaml. */
public final class ErrorResponseContract {

    private static final ObjectMapper JSON = new ObjectMapper();
    private static final Pattern CODE = Pattern.compile("\\b[A-Z][A-Z_]{2,}\\b");
    private static final Pattern TRACE_ID = Pattern.compile("^[0-9a-f]{32}$");

    private ErrorResponseContract() {
    }

    public static Path specPath() {
        return Path.of(System.getProperty("sheasy.spec.dir", "../../specs"), "api.openapi.yaml");
    }

    public static JsonNode spec() {
        try {
            return new ObjectMapper(new YAMLFactory()).readTree(Files.readString(specPath()));
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }

    public static JsonNode schema() {
        return spec().path("components").path("schemas").path("ErrorResponse");
    }

    /** Codes listed in the {@code ErrorResponse.code} description. */
    public static Set<String> specCodes() {
        Set<String> codes = new HashSet<>();
        Matcher matcher = CODE.matcher(schema().path("properties").path("code").path("description").asText());
        while (matcher.find()) {
            codes.add(matcher.group());
        }
        return codes;
    }

    public static JsonNode assertConforms(String body) {
        JsonNode json;
        try {
            json = JSON.readTree(body);
        } catch (IOException e) {
            throw new AssertionError("Error body is not JSON: " + body, e);
        }
        JsonNode schema = schema();
        assertThat(json.isObject()).as("error body is an object").isTrue();
        schema.path("required").forEach(required ->
                assertThat(json.has(required.asText())).as("required field %s in %s", required.asText(), body).isTrue());
        Iterator<Map.Entry<String, JsonNode>> fields = json.fields();
        while (fields.hasNext()) {
            Map.Entry<String, JsonNode> field = fields.next();
            JsonNode property = schema.path("properties").path(field.getKey());
            assertThat(property.isMissingNode()).as("field %s is defined in ErrorResponse", field.getKey()).isFalse();
            String type = property.path("type").asText();
            if ("string".equals(type)) {
                assertThat(field.getValue().isTextual()).as("%s is a string", field.getKey()).isTrue();
            } else if ("object".equals(type)) {
                assertThat(field.getValue().isObject()).as("%s is an object", field.getKey()).isTrue();
            }
        }
        assertThat(specCodes()).as("code is in the spec list").contains(json.path("code").asText());
        assertThat(json.path("traceId").asText()).matches(TRACE_ID);
        assertThat(body).doesNotContain("Exception").doesNotContain("\tat ").doesNotContain("stackTrace");
        return json;
    }
}
