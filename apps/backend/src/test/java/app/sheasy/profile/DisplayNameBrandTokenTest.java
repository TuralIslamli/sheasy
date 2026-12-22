package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** TECH-17: the slug brand-token rule (D-78, D-79) applied to a display name. No Spring context. */
class DisplayNameBrandTokenTest {

    @ParameterizedTest
    @ValueSource(strings = {"Kapital Bank", "kapital bank", "Sheasy Support", "Official Sheasy", "Bir Bank", "BirPay", "Bir-Pay",
            "Kapital Banka", "Akapital Bank", "S.h.e.a.s.y", "She'asy", "Шеасы", "Sheаsy", "KAPİTAL BANK", "Kapital  Bank",
            "Aynur Sheasy", "Shéasy", "Ｓｈｅａｓｙ", "Kapitál Bank"})
    void brandNamesAreReserved(String name) {
        assertThat(SlugService.containsBrandToken(name)).as(name).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"Lash Easy", "Polish Easy", "Brow Lash Easy", "Ayshe Asya", "Sabir Payizova", "Sabir Bank",
            "Kebir Bank", "Kapital", "Aynur", "Səbinə Bank", "Akapital Banka"})
    void lookAlikesAndAcceptedRiskAreAllowed(String name) {
        assertThat(SlugService.containsBrandToken(name)).as(name).isFalse();
    }

    /** Idrak (QA): real Azerbaijani and Russian names that contain "bir", "bank", "pay", "she" or "kapital" stay allowed. */
    @ParameterizedTest
    @ValueSource(strings = {"Sabir", "Kebir", "Əsəd Bankov", "Sabir Bankov", "Kəbirə Payızova", "Bəşir Paşayev", "Şeyda Əsədova",
            "Aişə Asya", "Ayşə Səbinə", "Birnarə", "Pəri Bankova", "Kapitalina", "Сабир Банков", "Шейда", "Nail-Bar Sabina",
            "Bir Sevgi", "Sheyda Beauty"})
    void azerbaijaniNamesAreAllowed(String name) {
        assertThat(SlugService.containsBrandToken(name)).as(name).isFalse();
    }

    /** TECH-06 (Leyla): Cyrillic and Greek letters that look Latin. */
    @ParameterizedTest
    @ValueSource(strings = {"Sheas\u0443", "S\u04BBeasy", "\u0405heasy", "Sheas\u03BD", "She\u03B1sy", "B\u0456rbank",
            "\u0412\u0456r\u0420\u0430y", "K\u0430pit\u03B1l B\u0430nk", "SHE\u0391SY",
            "\u0392irbank", "\u0392\u0399\u0420bank", "S\u0397easy", "B\u03B9rbank", "B\u04CFrbank", "B\u04C0rbank",
            "\u039C\u03A7 Sheasy"})
    void homoglyphsOfBrandsAreReserved(String name) {
        assertThat(SlugService.containsBrandToken(name)).as(name).isTrue();
    }

    @ParameterizedTest
    @ValueSource(strings = {"Анна Петрова", "Сабина Керимова", "Ольга Сергеевна", "Айсель Ахмедова", "Тахмина Вагабова",
            "Елена", "Мехрибан Расулова", "Ελένη Παπαδοπούλου"})
    void ordinaryCyrillicAndGreekNamesAreAllowed(String name) {
        assertThat(SlugService.containsBrandToken(name)).as(name).isFalse();
    }
}
