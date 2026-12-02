package app.sheasy.common.text;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** D-81 (TECH-21): iOS Smart Punctuation apostrophes are stored as the ASCII one and pass the pattern check. */
class PersonNameTest {

    @ParameterizedTest
    @ValueSource(strings = {"’", "ʼ", "‘"})
    void typographicApostropheBecomesAscii(String apostrophe) {
        String normalized = PersonName.normalize("O" + apostrophe + "Neil");

        assertThat(normalized).isEqualTo("O'Neil");
        assertThat(PersonName.violation(normalized)).isNull();
    }
}
