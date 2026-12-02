package app.sheasy.common.text;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

/** PROFILE-02 rule 5 transliteration (AZ part = D-70 folding, reused by TECH-07). */
class TextFoldTest {

    @Test
    void foldsAzerbaijaniLettersInBothCases() {
        assertThat(TextFold.fold("Əə Iı İi Öö Üü Şş Çç Ğğ")).isEqualTo("ee ii ii oo uu ss cc gg");
        assertThat(TextFold.fold("Aynur Məmmədova")).isEqualTo("aynur memmedova");
    }

    @Test
    void transliteratesRussian() {
        assertThat(TextFold.fold("абвгдеёжзийклмнопрстуфхцчшщъыьэюя"))
                .isEqualTo("abvgdeyozhziyklmnoprstufkhtschshshchyeyuya");
        assertThat(TextFold.fold("Айнур Мамедова Ёлка Щука Объём")).isEqualTo("aynur mamedova yolka shchuka obyom");
    }

    @Test
    void keepsOtherCharactersLowerCased() {
        assertThat(TextFold.fold("O'Neil-Ré 12")).isEqualTo("o'neil-ré 12");
    }
}
