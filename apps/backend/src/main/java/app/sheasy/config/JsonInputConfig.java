package app.sheasy.config;

import app.sheasy.common.text.ControlCharacters;
import org.springframework.boot.jackson.autoconfigure.JsonMapperBuilderCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import tools.jackson.core.JsonParser;
import tools.jackson.core.StreamReadFeature;
import tools.jackson.databind.DeserializationContext;
import tools.jackson.databind.DeserializationFeature;
import tools.jackson.databind.MapperFeature;
import tools.jackson.databind.cfg.CoercionAction;
import tools.jackson.databind.cfg.CoercionInputShape;
import tools.jackson.databind.cfg.EnumFeature;
import tools.jackson.databind.deser.jdk.StringDeserializer;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.module.SimpleModule;
import tools.jackson.databind.type.LogicalType;

/**
 * Rules for every JSON request body.
 * <p>
 * TECH-10: a string with a control character ({@link ControlCharacters}) is {@code 400 VALIDATION_ERROR} with
 * {@code {field, format}} (the existing handler for unreadable bodies). It also covers properties read as raw JSON
 * values ({@code Object}), list elements and map values: Jackson uses a registered {@code String} deserializer there.
 * <p>
 * TECH-05 (Idrak PROFILE-01 D1): no type coercion. A number is not an enum index ({@code {"locale":1}} was {@code ru}),
 * {@code 15.9} is not an integer, {@code "15"} is not a number or boolean, and a number or boolean is not a string. Each
 * is {@code 400 VALIDATION_ERROR} with {@code {field, enum|format}}.
 * <p>
 * SUP-T0 (specs/support-tools.md §2.4 rule 5): a key twice in one object ({@code {"confirm":false,"confirm":true}}) is
 * {@code 400 VALIDATION_ERROR} for the whole API, so an ambiguous body is never read «last value wins».
 */
@Configuration(proxyBeanMethods = false)
public class JsonInputConfig {

    @Bean
    JsonMapperBuilderCustomizer jsonInputRules() {
        return JsonInputConfig::apply;
    }

    /** Static, so a unit test can build the same mapper without the Spring context. */
    public static void apply(JsonMapper.Builder builder) {
        builder.addModule(new SimpleModule("sheasy-json-input").addDeserializer(String.class, new NoControlCharacters()))
                .enable(StreamReadFeature.STRICT_DUPLICATE_DETECTION)
                .enable(EnumFeature.FAIL_ON_NUMBERS_FOR_ENUMS)
                .disable(DeserializationFeature.ACCEPT_FLOAT_AS_INT)
                .disable(MapperFeature.ALLOW_COERCION_OF_SCALARS)
                .withCoercionConfig(LogicalType.Textual, config -> config
                        .setCoercion(CoercionInputShape.Integer, CoercionAction.Fail)
                        .setCoercion(CoercionInputShape.Float, CoercionAction.Fail)
                        .setCoercion(CoercionInputShape.Boolean, CoercionAction.Fail));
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
