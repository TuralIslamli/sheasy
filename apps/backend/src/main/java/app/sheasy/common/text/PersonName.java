package app.sheasy.common.text;

import java.text.Normalizer;
import java.util.regex.Pattern;

/** Name rules shared by the master's {@code displayName} (PROFILE-01 rule 1) and client names (release-1 §6.11 rule 9). */
public final class PersonName {

    private static final Pattern WHITESPACE = Pattern.compile("\\s+", Pattern.UNICODE_CHARACTER_CLASS);
    private static final Pattern LETTERS = Pattern.compile("^[\\p{L}][\\p{L} .'-]*$");

    private PersonName() {
    }

    /** Person names (D-123): NFC first, else a combining mark fails the letter pattern; then {@link #collapse}. */
    public static String normalize(String raw) {
        return collapse(Normalizer.normalize(raw, Normalizer.Form.NFC));
    }

    /**
     * Collapses inner whitespace first, then strips: NBSP is whitespace for the regex but not for {@code strip()}.
     * iOS Smart Punctuation apostrophes (U+2018, U+2019, U+02BC) become {@code '} before the pattern check (D-81).
     * Also used alone for service names, which are not person names (no NFC).
     */
    public static String collapse(String raw) {
        return WHITESPACE.matcher(raw).replaceAll(" ").strip().replaceAll("[\u2018\u2019\u02BC]", "'");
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
}
