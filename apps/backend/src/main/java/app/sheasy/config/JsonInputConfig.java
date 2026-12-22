package app.sheasy.config;

import app.sheasy.common.text.ControlCharacters;
import org.springframework.boot.jackson.autoconfigure.JsonMapperBuilderCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import tools.jackson.core.JsonParser;
import tools.jackson.databind.DeserializationContext;
import tools.jackson.databind.deser.jdk.StringDeserializer;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.module.SimpleModule;

/**
 * Rules for every JSON request body.
 * <p>
 * TECH-10: a string with a control character ({@link ControlCharacters}) is {@code 400 VALIDATION_ERROR} with
 * {@code {field, format}} (the existing handler for unreadable bodies). It also covers properties read as raw JSON
 * values ({@code Object}), list elements and map values: Jackson uses a registered {@code String} deserializer there.
 */
@Configuration(proxyBeanMethods = false)
public class JsonInputConfig {

    @Bean
    JsonMapperBuilderCustomizer jsonInputRules() {
        return JsonInputConfig::apply;
    }

    /** Static, so a unit test can build the same mapper without the Spring context. */
    public static void apply(JsonMapper.Builder builder) {
        builder.addModule(new SimpleModule("sheasy-json-input").addDeserializer(String.class, new NoControlCharacters()));
    }

    static final class NoControlCharacters extends StringDeserializer {

        @Override
        public String deserialize(JsonParser parser, DeserializationContext context) {
            String value = super.deserialize(parser, context);
            // The message never contains the value (it may be PII).
            return value != null && ControlCharacters.present(value)
                    ? context.reportInputMismatch(this, "Control character in a string") : value;
        }
    }
}
