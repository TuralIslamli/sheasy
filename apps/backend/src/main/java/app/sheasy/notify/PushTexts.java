package app.sheasy.notify;

import app.sheasy.auth.AppLocale;
import java.time.LocalDate;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import java.util.Map;

/** Title and body of the {@code booking.created} push by {@code users.locale} (NOTIFY-02 rules 3–4). */
final class PushTexts {

    static final int MAX_CHARS = 30;
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH:mm");
    private static final Map<AppLocale, String> TITLE = Map.of(
            AppLocale.az, "Yeni online qeyd", AppLocale.ru, "Новая онлайн-запись", AppLocale.en, "New online booking");
    private static final Map<AppLocale, String> TODAY = Map.of(AppLocale.az, "bu gün", AppLocale.ru, "сегодня", AppLocale.en, "today");
    private static final Map<AppLocale, String> TOMORROW = Map.of(AppLocale.az, "sabah", AppLocale.ru, "завтра", AppLocale.en, "tomorrow");

    private PushTexts() {
    }

    static String title(AppLocale locale) {
        return TITLE.get(locale);
    }

    /** {@code {clientName} · {serviceName} · {date}, {time}}; {@code startsAt} and {@code today} in Asia/Baku. */
    static String body(AppLocale locale, String clientName, String serviceName, ZonedDateTime startsAt, LocalDate today) {
        LocalDate day = startsAt.toLocalDate();
        String date = day.equals(today) ? TODAY.get(locale)
                : day.equals(today.plusDays(1)) ? TOMORROW.get(locale)
                : DateTimeFormatter.ofPattern("d MMMM", Locale.of(locale.name())).format(day); // CLDR: 2 dekabr / 2 декабря / 2 December
        return cut(clientName) + " · " + cut(serviceName) + " · " + date + ", " + TIME.format(startsAt);
    }

    /** First 30 characters + {@code …}; counts code points, so a surrogate pair is never split. */
    static String cut(String text) {
        return text.codePointCount(0, text.length()) <= MAX_CHARS ? text
                : text.substring(0, text.offsetByCodePoints(0, MAX_CHARS)) + "…";
    }
}
