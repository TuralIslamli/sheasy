package app.sheasy.config;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.sheasy.common.text.ControlCharacters;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;
import tools.jackson.databind.DatabindException;
import tools.jackson.databind.json.JsonMapper;

/** Docker-free: the mapper rules of {@link JsonInputConfig} (TECH-10, TECH-05). */
class JsonInputConfigTest {

    static final JsonMapper MAPPER = mapper();

    static JsonMapper mapper() {
        JsonMapper.Builder builder = JsonMapper.builder();
        JsonInputConfig.apply(builder);
        return builder.build();
    }

    record Typed(String name, List<String> tags, Map<String, String> labels) {
    }

    record Raw(Object notes) {
    }

    enum Lang { az, ru, en }

    record Strict(Lang locale, List<Lang> sectors, Integer minutes, int count, Boolean active, String name) {
    }

    /** TECH-05: no coercion between JSON types. */
    @ParameterizedTest
    @CsvSource(delimiter = '|', value = {
            "{\"locale\":1}            | locale",
            "{\"locale\":0.0}          | locale",
            "{\"sectors\":[\"az\",0]}  | sectors",
            "{\"minutes\":15.9}        | minutes",
            "{\"minutes\":15.0}        | minutes",
            "{\"minutes\":\"15\"}      | minutes",
            "{\"minutes\":true}        | minutes",
            "{\"count\":\"15\"}        | count",
            "{\"count\":1.5}           | count",
            "{\"active\":\"true\"}     | active",
            "{\"active\":1}            | active",
            "{\"name\":10}             | name",
            "{\"name\":1.5}            | name",
            "{\"name\":true}           | name"})
    void scalarsAreNeverCoerced(String json, String property) {
        assertRejectedAt(() -> MAPPER.readValue(json, Strict.class), property);
    }

    /** SUP-T0 S-SEC-1c: a key twice in one object is rejected, at any depth and for raw values too. */
    @ParameterizedTest
    @ValueSource(strings = {"{\"name\":\"a\",\"name\":\"b\"}", "{\"active\":false,\"active\":true}",
            "{\"labels\":{\"k\":\"a\",\"k\":\"b\"}}"})
    void duplicateKeysAreRejected(String json) {
        assertThatThrownBy(() -> MAPPER.readValue(json, Strict.class)).isInstanceOf(tools.jackson.core.JacksonException.class);
        assertThatThrownBy(() -> MAPPER.readValue(json, Raw.class)).isInstanceOf(tools.jackson.core.JacksonException.class);
    }

    @Test
    void valuesOfTheRightTypeAreRead() throws Exception {
        assertThat(MAPPER.readValue("{\"locale\":\"ru\",\"sectors\":[\"en\"],\"minutes\":15,\"count\":2,\"active\":false,"
                + "\"name\":\"x\"}", Strict.class)).isEqualTo(new Strict(Lang.ru, List.of(Lang.en), 15, 2, false, "x"));
        assertThat(MAPPER.readValue("{\"minutes\":null,\"count\":0,\"active\":null,\"name\":null}", Strict.class))
                .isEqualTo(new Strict(null, null, null, 0, null, null));
        // Raw values (Object) keep their JSON type: validators decide (ServiceRequest, RegisterDeviceRequest).
        assertThat(MAPPER.readValue("{\"notes\":15}", Raw.class).notes()).isEqualTo(15);
    }

    @ParameterizedTest
    @ValueSource(strings = {"\\u0000", "\\u0001", "\\u001b", "\\u007f", "\\u0085", "\\u009f"})
    void controlCharactersAreRejectedInEveryKindOfStringProperty(String escape) {
        String text = "\"a" + escape + "b\"";
        assertRejectedAt(() -> MAPPER.readValue("{\"name\":" + text + "}", Typed.class), "name");
        assertRejectedAt(() -> MAPPER.readValue("{\"tags\":[\"ok\"," + text + "]}", Typed.class), "tags");
        assertRejectedAt(() -> MAPPER.readValue("{\"labels\":{\"k\":" + text + "}}", Typed.class), "labels");
        assertRejectedAt(() -> MAPPER.readValue("{\"notes\":" + text + "}", Raw.class), "notes");
        assertRejectedAt(() -> MAPPER.readValue("{\"notes\":[" + text + "]}", Raw.class), "notes");
    }

    @Test
    void tabLineFeedCarriageReturnAndOrdinaryTextAreKept() throws Exception {
        String notes = "Qeyd: \"Şəhla\"\tsaat 10\r\nстрока 💅 \u200b\u00a0";
        assertThat(MAPPER.readValue("{\"notes\":" + MAPPER.writeValueAsString(notes) + "}", Raw.class).notes()).isEqualTo(notes);
        assertThat(MAPPER.readValue("{\"name\":\"Leyla\",\"tags\":[\"a\"],\"labels\":{\"k\":\"v\"}}", Typed.class))
                .isEqualTo(new Typed("Leyla", List.of("a"), Map.of("k", "v")));
        assertThat(MAPPER.readValue("{\"name\":null}", Typed.class).name()).isNull();
    }

    @Test
    void theErrorMessageNeverContainsTheValue() {
        assertThatThrownBy(() -> MAPPER.readValue("{\"name\":\"Qzxsecret\\u0000\"}", Typed.class))
                .isInstanceOf(DatabindException.class).message().doesNotContain("Qzxsecret");
    }

    @Test
    void controlCharacterRange() {
        for (int c = 0; c < 0x110000; c++) {
            boolean control = (c < 0x20 || (c >= 0x7f && c <= 0x9f)) && c != '\t' && c != '\n' && c != '\r';
            assertThat(ControlCharacters.present(new String(Character.toChars(c)))).as("U+%04X", c).isEqualTo(control);
        }
    }

    private static void assertRejectedAt(org.assertj.core.api.ThrowableAssert.ThrowingCallable call, String property) {
        assertThatThrownBy(call).isInstanceOfSatisfying(DatabindException.class,
                e -> assertThat(e.getPath().get(0).getPropertyName()).isEqualTo(property));
    }
}
