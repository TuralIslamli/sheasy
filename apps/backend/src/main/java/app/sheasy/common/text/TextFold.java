package app.sheasy.common.text;

import java.util.Locale;
import java.util.Map;

/**
 * Lower-case Latin folding of Azerbaijani and Russian letters (PROFILE-02 rule 5; AZ part = D-70). Shared by the slug
 * from the name and the slug brand check. The search and service-name uniqueness of TECH-07 fold in SQL instead
 * ({@code az_fold}, V6: AZ letters only, no RU transliteration). Other characters are kept as they are (lower-cased).
 */
public final class TextFold {

    private static final Map<Integer, String> LETTERS = Map.ofEntries(
            // AZ (D-70); İ and I are handled before lower-casing
            Map.entry((int) 'ə', "e"), Map.entry((int) 'ı', "i"), Map.entry((int) 'ö', "o"), Map.entry((int) 'ü', "u"),
            Map.entry((int) 'ş', "s"), Map.entry((int) 'ç', "c"), Map.entry((int) 'ğ', "g"),
            // RU
            Map.entry((int) 'а', "a"), Map.entry((int) 'б', "b"), Map.entry((int) 'в', "v"), Map.entry((int) 'г', "g"),
            Map.entry((int) 'д', "d"), Map.entry((int) 'е', "e"), Map.entry((int) 'ё', "yo"), Map.entry((int) 'ж', "zh"),
            Map.entry((int) 'з', "z"), Map.entry((int) 'и', "i"), Map.entry((int) 'й', "y"), Map.entry((int) 'к', "k"),
            Map.entry((int) 'л', "l"), Map.entry((int) 'м', "m"), Map.entry((int) 'н', "n"), Map.entry((int) 'о', "o"),
            Map.entry((int) 'п', "p"), Map.entry((int) 'р', "r"), Map.entry((int) 'с', "s"), Map.entry((int) 'т', "t"),
            Map.entry((int) 'у', "u"), Map.entry((int) 'ф', "f"), Map.entry((int) 'х', "kh"), Map.entry((int) 'ц', "ts"),
            Map.entry((int) 'ч', "ch"), Map.entry((int) 'ш', "sh"), Map.entry((int) 'щ', "shch"), Map.entry((int) 'ъ', ""),
            Map.entry((int) 'ы', "y"), Map.entry((int) 'ь', ""), Map.entry((int) 'э', "e"), Map.entry((int) 'ю', "yu"),
            Map.entry((int) 'я', "ya"));

    private TextFold() {
    }

    public static String fold(String text) {
        // Locale.ROOT lower-cases İ to "i" + combining dot: replace it first.
        String lower = text.replace('İ', 'i').toLowerCase(Locale.ROOT);
        StringBuilder folded = new StringBuilder(lower.length());
        lower.codePoints().forEach(c -> {
            String latin = LETTERS.get(c);
            if (latin != null) {
                folded.append(latin);
            } else {
                folded.appendCodePoint(c);
            }
        });
        return folded.toString();
    }
}
