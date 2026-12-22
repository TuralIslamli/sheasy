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
}
