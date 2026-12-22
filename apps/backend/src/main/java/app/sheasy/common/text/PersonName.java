package app.sheasy.common.text;

import java.text.Normalizer;
import java.util.regex.Pattern;

/**
 * Name rules: the strict {@link #violation} for the master's own {@code displayName} (PROFILE-01 rule 1) and the free
 * {@link #clientViolation} for client names (Tural 22.12: a client name is the master's own note).
 */
public final class PersonName {

    private static final Pattern WHITESPACE = Pattern.compile("\\s+", Pattern.UNICODE_CHARACTER_CLASS);
    private static final Pattern LETTERS = Pattern.compile("^[\\p{L}][\\p{L} .'-]*$");
    // Client names (Leyla, Idrak, PR #200): U+200D only between emoji parts; Zalgo or a lone surrogate; visible characters.
    // TECH-64: also the only three flags with tags: England (gbeng), Scotland (gbsct), Wales (gbwls). Other tags could hide text.
    private static final Pattern EMOJI_SEQUENCE = Pattern.compile(
            "(?:\\p{IsExtended_Pictographic}|[\\x{1F3FB}-\\x{1F3FF}\\x{FE0F}])\\x{200D}(?=\\p{IsExtended_Pictographic})"
                    + "|\\x{1F3F4}\\x{E0067}\\x{E0062}(?:\\x{E0065}\\x{E006E}\\x{E0067}|\\x{E0073}\\x{E0063}\\x{E0074}|\\x{E0077}\\x{E006C}\\x{E0073})\\x{E007F}");
    public static final Pattern NOT_TEXT = Pattern.compile("\\p{M}{5}|\\p{Cs}");
    private static final Pattern VISIBLE = Pattern.compile("[\\p{L}\\p{N}\\p{P}\\p{S}&&[^\\u2800\\uFFFC\\u303F\\x{1D159}\\x{13441}\\x{13442}]]");
    // TECH-61: NFC is quadratic on a long run of combining marks. 60 code points take at most 240 UTF-16 units in NFD.
    private static final int MAX_RAW_LENGTH = 512;
    private static final String TOO_LONG = "a".repeat(61);

    private PersonName() {
    }

    /**
     * Person names (D-123): NFC first, else a combining mark fails the letter pattern; then {@link #collapse}. An input over
     * {@link #MAX_RAW_LENGTH} is not normalized: the result is a stand-in that both violation checks answer with {@code too_long}.
     */
    public static String normalize(String raw) {
        if (raw.length() > MAX_RAW_LENGTH) {
            return TOO_LONG;
        }
        return collapse(Normalizer.normalize(raw, Normalizer.Form.NFC));
    }

    /**
     * Collapses inner whitespace first, then strips: NBSP is whitespace for the regex but not for {@code strip()}.
     * iOS Smart Punctuation apostrophes (U+2018, U+2019, U+02BC) become {@code '} before the pattern check (D-81).
     * Also used alone for service names, which are not person names (no NFC).
     */
    public static String collapse(String raw) {
        return singleSpaced(raw).replaceAll("[\u2018\u2019\u02BC]", "'");
    }

    /** Every run of whitespace (line breaks, NBSP too) becomes one space, then strip. */
    public static String singleSpaced(String raw) {
        return WHITESPACE.matcher(raw).replaceAll(" ").strip();
    }

    /**
     * @return {@code null} when the normalized name is valid, else the error code ({@code format} for an invisible
     *         character (TECH-06, {@link ControlCharacters#invisiblePresent}), {@code too_short, too_long, pattern})
     */
    public static String violation(String normalized) {
        if (ControlCharacters.invisiblePresent(normalized)) {
            return "format";
        }
        int length = normalized.codePointCount(0, normalized.length());
        if (length < 2) {
            return "too_short";
        }
        if (length > 60) {
            return "too_long";
        }
        return LETTERS.matcher(normalized).matches() ? null : "pattern";
    }

    /** {@link ControlCharacters#invisiblePresent}, except U+200D between emoji parts and the tags of the three flags. */
    public static boolean invisibleOutsideEmoji(String text) {
        return ControlCharacters.invisiblePresent(EMOJI_SEQUENCE.matcher(text).replaceAll(""));
    }

    /**
     * Client names (Tural 22.12, AUD-02): any visible characters (letters, digits, brackets, punctuation, emoji).
     * {@code format} (TECH-06, PR #200): an invisible character (U+200D and tags only inside an emoji sequence), five combining
     * marks in a row (Zalgo), a lone surrogate (stored as «?»), or no visible character in a non-empty name.
     * {@code too_short}: fewer than 2 visible characters (the symbols that {@link #VISIBLE} excludes are drawn blank);
     * {@code too_long}: over 60 code points of any kind. Control characters never get here: {@code JsonInputConfig} rejects them in every request string.
     *
     * @return {@code null} when valid, else {@code format}, {@code too_short} or {@code too_long}
     */
    public static String clientViolation(String normalized) {
        long visible = VISIBLE.matcher(normalized).results().count();
        if (invisibleOutsideEmoji(normalized) || NOT_TEXT.matcher(normalized).find()
                || visible == 0 && !normalized.isEmpty()) {
            return "format";
        }
        if (visible < 2) {
            return "too_short";
        }
        return normalized.codePointCount(0, normalized.length()) > 60 ? "too_long" : null;
    }
}
