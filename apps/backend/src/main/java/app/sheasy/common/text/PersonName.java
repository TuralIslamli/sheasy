package app.sheasy.common.text;

import java.util.regex.Pattern;

/**
 * Name rules: the strict {@link #violation} for the master's own {@code displayName} (PROFILE-01 rule 1) and the free
 * {@link #clientViolation} for client names (Tural 22.12: a client name is the master's own note).
 */
public final class PersonName {

    private static final Pattern WHITESPACE = Pattern.compile("\\s+", Pattern.UNICODE_CHARACTER_CLASS);
    private static final Pattern LETTERS = Pattern.compile("^[\\p{L}][\\p{L} .'-]*$");

    private PersonName() {
    }

    /**
     * Collapses inner whitespace first, then strips: NBSP is whitespace for the regex but not for {@code strip()}.
     * iOS Smart Punctuation apostrophes (U+2018, U+2019, U+02BC) become {@code '} before the pattern check (D-81).
     */
    public static String normalize(String raw) {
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

    /**
     * Client names (Tural 22.12, AUD-02): any visible characters (letters, digits, brackets, punctuation, emoji), 2–60
     * code points. Invisible characters stay {@code format} (TECH-06) except U+200D, which joins emoji sequences.
     * Control characters never get here: {@code JsonInputConfig} rejects them in every request string.
     *
     * @return {@code null} when valid, else {@code format}, {@code too_short} or {@code too_long}
     */
    public static String clientViolation(String normalized) {
        if (ControlCharacters.invisiblePresent(normalized.replace("\u200D", ""))) {
            return "format";
        }
        int length = normalized.codePointCount(0, normalized.length());
        return length < 2 ? "too_short" : length > 60 ? "too_long" : null;
    }
}
