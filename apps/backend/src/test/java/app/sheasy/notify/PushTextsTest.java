package app.sheasy.notify;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.AppLocale;
import app.sheasy.config.TimeConfig;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZonedDateTime;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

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
    /** QA (Idrak): edges of «bu gün» / «sabah», December → January, the 30th character. */
    @Test
    void qaEdgeCases() {
        // 23:58 today in Baku, the appointment at 00:05: it is tomorrow
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2026-12-01T00:05"), TODAY)).endsWith("sabah, 00:05");
        LocalDate dec31 = LocalDate.of(2026, 12, 31);
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2026-12-31T23:59"), dec31)).endsWith("bu gün, 23:59");
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2027-01-01T10:00"), dec31)).endsWith("sabah, 10:00");
        assertThat(PushTexts.body(AppLocale.ru, "A", "B", at("2027-01-01T10:00"), dec31)).endsWith("завтра, 10:00");
        assertThat(PushTexts.body(AppLocale.en, "A", "B", at("2027-01-01T10:00"), dec31)).endsWith("tomorrow, 10:00");
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2027-01-02T10:00"), dec31)).endsWith(" · 2 yanvar, 10:00");
        assertThat(PushTexts.body(AppLocale.ru, "A", "B", at("2027-01-02T10:00"), dec31)).endsWith(" · 2 января, 10:00");
        assertThat(PushTexts.body(AppLocale.en, "A", "B", at("2027-01-02T10:00"), dec31)).endsWith(" · 2 January, 10:00");
        // a date before today (should not happen for a new booking) is not «bu gün»
        assertThat(PushTexts.body(AppLocale.az, "A", "B", at("2026-11-29T10:00"), TODAY)).endsWith("29 noyabr, 10:00");

        assertThat(PushTexts.cut("a".repeat(31))).isEqualTo("a".repeat(30) + "…");
        assertThat(PushTexts.cut("Ayşən Məmmədova-Əliyeva Şükürə")).hasSize(30).doesNotEndWith("…"); // AZ letters, 30 chars
        String emojiAt30 = "a".repeat(29) + "😀";
        assertThat(PushTexts.cut(emojiAt30)).isEqualTo(emojiAt30);
        assertThat(PushTexts.cut(emojiAt30 + "b")).isEqualTo(emojiAt30 + "…");
        String emojiAt31 = "a".repeat(30) + "😀";
        assertThat(PushTexts.cut(emojiAt31)).isEqualTo("a".repeat(30) + "…");
        assertThat(PushTexts.cut(emojiAt31)).doesNotContain("\uD83D");
    }

    private static final String ENGLAND = "🏴\uDB40\uDC67\uDB40\uDC62\uDB40\uDC65\uDB40\uDC6E\uDB40\uDC67\uDB40\uDC7F";

    /** TECH-69: the cut counts visible characters, so the 30th is kept whole and the 31st is dropped whole. */
    @ParameterizedTest
    @ValueSource(strings = {"🇦🇿", "👩\u200D🦰", "🙂\u200D↔\uFE0F", "👍🏽", "👩🏽\u200D💻", ENGLAND, "s\u0327", "e\u0323\u0302", "❤\uFE0F"})
    void aCompositeCharacterIsNeverSplit(String character) {
        String last = "a".repeat(29) + character;
        assertThat(PushTexts.cut(last)).isEqualTo(last);
        assertThat(PushTexts.cut(last + "b")).isEqualTo(last + "…");
        assertThat(PushTexts.cut("a".repeat(30) + character)).isEqualTo("a".repeat(30) + "…");
        assertThat(PushTexts.cut(character.repeat(30))).isEqualTo(character.repeat(30));
        assertThat(PushTexts.cut(character.repeat(31))).isEqualTo(character.repeat(30) + "…");
    }

    /** Neighbouring flags are pairs of the same kind of letters: the cut stays between the pairs. */
    @Test
    void flagsInARowAreCutBetweenFlags() {
        assertThat(PushTexts.cut("a".repeat(29) + "🇦🇿🇹🇷")).isEqualTo("a".repeat(29) + "🇦🇿…");
    }
}
