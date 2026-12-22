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

    /** Tural 22.12 (AUD-02): client names take any visible characters; ZWJ joins emoji. */
    @ParameterizedTest
    @ValueSource(strings = {"Aysel 2", "Leyla (salon)", "Nərmin 🌸", "Ana 👩‍👧", "07", "a@b.az"})
    void clientNameTakesAnyVisibleCharacters(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isNull();
        assertThat(PersonName.violation(PersonName.normalize(name))).isNotNull();
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   ", "\u00A0\t ", "A", "A\u200BB", "\u2060Aysel"})
    void clientNameRejectsEmptyShortAndInvisible(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isNotNull();
        assertThat(PersonName.clientViolation("a".repeat(61))).isEqualTo("too_long");
    }

    /** TECH-06 (Leyla): one class of invisible characters, one code; Hangul fillers are letters by category. */
    @ParameterizedTest
    @ValueSource(ints = {0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF, 0x200E, 0x202E, 0x00AD, 0x115F, 0x1160, 0x3164, 0xFFA0,
            0xE0041})
    void invisibleCharacterIsFormat(int codePoint) {
        String name = PersonName.normalize("Ay" + new String(Character.toChars(codePoint)) + "nur");

        assertThat(PersonName.violation(name)).isEqualTo("format");
        assertThat(PersonName.violation(new String(Character.toChars(codePoint)) + "Aynur")).isEqualTo("format");
    }
}
