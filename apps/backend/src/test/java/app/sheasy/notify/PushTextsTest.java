package app.sheasy.notify;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.AppLocale;
import app.sheasy.config.TimeConfig;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZonedDateTime;
import org.junit.jupiter.api.Test;

/** NOTIFY-02 rules 3–4: titles, relative days, month names in Asia/Baku, 30-character cut. */
class PushTextsTest {

    private static final LocalDate TODAY = LocalDate.of(2026, 11, 30);

    private static ZonedDateTime at(String local) {
        return LocalDateTime.parse(local).atZone(TimeConfig.BUSINESS_ZONE);
    }

    @Test
    void titlesByLocale() {
        assertThat(PushTexts.title(AppLocale.az)).isEqualTo("Yeni online qeyd");
        assertThat(PushTexts.title(AppLocale.ru)).isEqualTo("Новая онлайн-запись");
        assertThat(PushTexts.title(AppLocale.en)).isEqualTo("New online booking");
    }

    @Test
    void todayTomorrowAndOtherDays() {
        assertThat(PushTexts.body(AppLocale.az, "Aysel", "Manikür + Örtük", at("2026-12-01T14:30"), TODAY))
                .isEqualTo("Aysel · Manikür + Örtük · sabah, 14:30");
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2026-11-30T09:05"), TODAY)).isEqualTo("A · B · bu gün, 09:05");
        assertThat(PushTexts.body(AppLocale.ru, "A", "B", at("2026-11-30T09:05"), TODAY)).endsWith("сегодня, 09:05");
        assertThat(PushTexts.body(AppLocale.ru, "A", "B", at("2026-12-01T09:05"), TODAY)).endsWith("завтра, 09:05");
        assertThat(PushTexts.body(AppLocale.en, "A", "B", at("2026-11-30T23:45"), TODAY)).endsWith("today, 23:45");
        assertThat(PushTexts.body(AppLocale.en, "A", "B", at("2026-12-01T00:00"), TODAY)).endsWith("tomorrow, 00:00");
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2026-12-02T14:30"), TODAY)).endsWith("2 dekabr, 14:30");
        assertThat(PushTexts.body(AppLocale.ru, "A", "B", at("2026-12-02T14:30"), TODAY)).endsWith("2 декабря, 14:30");
        assertThat(PushTexts.body(AppLocale.en, "A", "B", at("2026-12-02T14:30"), TODAY)).endsWith("2 December, 14:30");
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2027-08-15T14:30"), TODAY)).endsWith("15 avqust, 14:30");
    }

    @Test
    void cutsAfter30CharactersWithoutSplittingSurrogates() {
        assertThat(PushTexts.cut("a".repeat(30))).isEqualTo("a".repeat(30));
        assertThat(PushTexts.cut("a".repeat(40))).isEqualTo("a".repeat(30) + "…");
        String emoji = "😀".repeat(31);
        assertThat(PushTexts.cut(emoji)).isEqualTo("😀".repeat(30) + "…");
        assertThat(PushTexts.body(AppLocale.az, "A", "s".repeat(31), at("2026-12-02T14:30"), TODAY))
                .isEqualTo("A · " + "s".repeat(30) + "… · 2 dekabr, 14:30");
    }
}
