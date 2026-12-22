package app.sheasy.common.text;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertTimeout;

import java.text.Normalizer;
import java.time.Duration;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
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
    @ValueSource(strings = {"Aysel 2", "Leyla (salon)", "Nərmin 🌸", "Ana 👩‍👧", "07", "a@b.az", "http://x.az", "🌸🌸"})
    void clientNameTakesAnyVisibleCharacters(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isNull();
        assertThat(PersonName.violation(PersonName.normalize(name))).isNotNull();
    }

    /**
     * PR #200 (Leyla, Idrak): emoji sequences (ZWJ, skin tone, VS16, keycap) and decomposed letters stay valid. Five combining
     * marks are counted after NFC (D-123): the first one of the last sample joins the letter, four are left.
     */
    @ParameterizedTest
    @ValueSource(strings = {"👩\u200D👧 Aysel", "👍🏽 Aysel", "👩🏽\u200D💻 Aysel", "❤\uFE0F\u200D🔥 Aysel", "1\uFE0F\u20E3 Ana",
            "A\u0438\u0306", "Əli", "S\u0327u\u0308ku\u0308r", "Nguye\u0323\u0302n",
            "Ze\u0301\u0302\u0303\u0304\u0305"})
    void clientNameKeepsEmojiSequencesAndCombiningMarks(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isNull();
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   ", "\u00A0\t ", "A", "🌸", "A\u034F", "A\u2800", "A\uFE0F"})
    void clientNameNeedsTwoVisibleCharacters(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isEqualTo("too_short");
    }

    @ParameterizedTest
    @MethodSource("invisibleOrBrokenNames")
    void clientNameThatIsInvisibleOrBrokenIsFormat(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isEqualTo("format");
    }

    /** Leyla's samples (PR #200): invisible-only, ZWJ outside emoji, Zalgo, lone surrogates; plus TECH-06 characters. */
    static Stream<String> invisibleOrBrokenNames() {
        String vs17 = new String(Character.toChars(0xE0100));
        return Stream.of("\u200D\u200D", "\uFE0F\uFE0F", "\u2800\u2800", "\u034F\u034F", vs17 + vs17, "A\u200DB", "A\u200D",
                "\u200D🌸🌸", "A" + "\u0301".repeat(59), "Ze\u0301\u0302\u0303\u0304\u0305\u0306", "\uD83D", "\uD83D\uD83D", "Aysel\uD83D",
                "Aysel\uDC69", "A\u200BB", "\u2060Aysel");
    }

    @ParameterizedTest
    @ValueSource(ints = {60, 61})
    void clientNameCountsEveryCodePointForTheMaximum(int length) {
        String name = "🌸" + "\u0301".repeat(4) + "a".repeat(length - 5);
        assertThat(PersonName.clientViolation(name)).isEqualTo(length == 60 ? null : "too_long");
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

    /** TECH-61: alternating combining classes make NFC reorder every mark; without the raw limit this takes many seconds. */
    @Test
    void hugeRunOfCombiningMarksIsTooLongWithoutNormalization() {
        String name = assertTimeout(Duration.ofSeconds(2), () -> PersonName.normalize("A" + "\u0301\u0323".repeat(60_000)));

        assertThat(PersonName.violation(name)).isEqualTo("too_long");
        assertThat(PersonName.clientViolation(name)).isEqualTo("too_long");
    }

    /** TECH-61: 60 code points in the longest decomposed form (4 units per letter) and of joined emoji stay valid. */
    @Test
    void sixtyCodePointsStayValidInTheirLongestForm() {
        String letters = "\u1F82".repeat(60);
        String decomposed = Normalizer.normalize(letters, Normalizer.Form.NFD);
        assertThat(decomposed).hasSize(240);
        assertThat(PersonName.normalize(decomposed)).isEqualTo(letters);
        assertThat(PersonName.violation(letters)).isNull();
        assertThat(PersonName.clientViolation(letters)).isNull();

        String emoji = "👩🏽\u200D💻".repeat(15);
        assertThat(emoji.codePointCount(0, emoji.length())).isEqualTo(60);
        assertThat(PersonName.clientViolation(PersonName.normalize(emoji))).isNull();
    }

    @Test
    void rawLimitIs512Units() {
        assertThat(PersonName.normalize("Ay" + " ".repeat(507) + "Nur")).isEqualTo("Ay Nur");
        assertThat(PersonName.violation(PersonName.normalize("Ay" + " ".repeat(508) + "Nur"))).isEqualTo("too_long");
    }

    /** TECH-64 B-1 (D-140): U+200D joins any emoji, also before an arrow (category Sm). */
    @ParameterizedTest
    @ValueSource(strings = {"🙂\u200D↔\uFE0F", "🙂\u200D↕\uFE0F", "🏃\u200D➡\uFE0F", "❤\uFE0F\u200D🔥", "👩🏽\u200D💻",
            "🧑\u200D🧑\u200D🧒", "🏳\uFE0F\u200D⚧\uFE0F", "👨\u200D🦰", "👁\uFE0F\u200D🗨\uFE0F"})
    void clientNameTakesJoinedEmoji(String emoji) {
        assertThat(PersonName.clientViolation(PersonName.normalize("Ana " + emoji))).isNull();
    }

    @ParameterizedTest
    @ValueSource(strings = {"Ana\u200DBob", "Ana 🙂\u200D", "Ana \u200D🙂", "Ana 🙂\u200DB", "Ana ↔\u200D+"})
    void joinerOutsideAnEmojiSequenceIsFormat(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isEqualTo("format");
    }

    /** TECH-64 B-2: England, Scotland, Wales; the name is kept as sent. */
    @ParameterizedTest
    @ValueSource(strings = {"gbeng", "gbsct", "gbwls"})
    void clientNameTakesTagFlags(String region) {
        String name = "Ana 🏴" + tags(region) + CANCEL_TAG;
        assertThat(PersonName.normalize(name)).isEqualTo(name);
        assertThat(PersonName.clientViolation(name)).isNull();
    }

    @ParameterizedTest
    @MethodSource("brokenTagFlags")
    void tagsOutsideAFlagAreFormat(String name) {
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isEqualTo("format");
    }

    static Stream<String> brokenTagFlags() {
        return Stream.of("Ana" + tags("gb"), "Ana 🏴" + tags("gb"), "Ana 🏴" + CANCEL_TAG, "Ana 🌸" + tags("gbeng") + CANCEL_TAG,
                "Ana 🏴" + tags("gbengxyz") + CANCEL_TAG, "Ana 🏴" + tags("usca") + CANCEL_TAG,
                "Ana 🏴" + tags("gbabc") + CANCEL_TAG, "Ana 🏴" + tags("gben") + CANCEL_TAG, "Ana 🏴" + tags("GBENG") + CANCEL_TAG,
                "Ana 🏴" + tags("gbeng") + CANCEL_TAG + CANCEL_TAG);
    }

    @ParameterizedTest
    @ValueSource(ints = {52, 53})
    void tagFlagIsSevenCodePoints(int letters) {
        String name = "a".repeat(letters) + " 🏴" + tags("gbeng") + CANCEL_TAG;
        assertThat(PersonName.clientViolation(PersonName.normalize(name))).isEqualTo(letters == 52 ? null : "too_long");
    }

    /** TECH-64 B-3: characters drawn as an empty space are not visible, but not forbidden either (like U+2800). */
    @ParameterizedTest
    @ValueSource(ints = {0x2800, 0xFFFC, 0x303F, 0x1D159, 0x13441, 0x13442})
    void blankSymbolIsNotVisible(int codePoint) {
        String blank = Character.toString(codePoint);
        assertThat(PersonName.clientViolation(PersonName.normalize(blank + blank))).isEqualTo("format");
        assertThat(PersonName.clientViolation(PersonName.normalize("A" + blank))).isEqualTo("too_short");
        assertThat(PersonName.clientViolation(PersonName.normalize("Ana" + blank))).isNull();
    }

    @Test
    void replacementCharacterIsVisible() {
        assertThat(PersonName.clientViolation(PersonName.normalize("\uFFFD\uFFFD"))).isNull();
    }

    private static final String CANCEL_TAG = Character.toString(0xE007F);

    private static String tags(String ascii) {
        StringBuilder tags = new StringBuilder();
        ascii.chars().forEach(c -> tags.appendCodePoint(0xE0000 + c));
        return tags.toString();
    }
}
