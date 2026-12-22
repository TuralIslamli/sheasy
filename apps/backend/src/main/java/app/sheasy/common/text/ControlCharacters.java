package app.sheasy.common.text;

/**
 * TECH-10 (Leyla F-4): control characters (Unicode {@code Cc}: U+0000–U+001F, U+007F–U+009F) are not accepted in any
 * text of a request. PostgreSQL rejects U+0000 (it was a {@code 500}); the others have no use in names, notes or ids.
 * Tab, line feed and carriage return stay allowed (multi-line notes; names collapse them as whitespace).
 */
public final class ControlCharacters {

    private ControlCharacters() {
    }

    public static boolean present(String text) {
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (Character.getType(c) == Character.CONTROL && c != '\t' && c != '\n' && c != '\r') {
                return true;
            }
        }
        return false;
    }

    /**
     * TECH-06 (Leyla): characters that print as nothing in a name: every format character (Unicode {@code Cf}: zero-width
     * U+200B–U+200D, U+2060, U+FEFF, bidi marks, soft hyphen…) and the Hangul fillers U+115F, U+1160, U+3164, U+FFA0
     * (letters by category). Names only: U+200D joins emoji in notes, so it is not rejected in every string.
     */
    public static boolean invisiblePresent(String text) {
        return text.codePoints().anyMatch(c -> Character.getType(c) == Character.FORMAT
                || c == 0x115F || c == 0x1160 || c == 0x3164 || c == 0xFFA0);
    }
}
