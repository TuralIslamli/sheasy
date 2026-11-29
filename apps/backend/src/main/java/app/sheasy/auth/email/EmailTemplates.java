package app.sheasy.auth.email;

import app.sheasy.auth.AppLocale;
import java.util.Map;

/** Email texts of release-1 §9 ({@code email_code_subject}, {@code email_code_body}). The code is only in the body. */
public final class EmailTemplates {

    private static final Map<AppLocale, String> CODE_SUBJECT = Map.of(
            AppLocale.az, "Sheasy təsdiq kodu",
            AppLocale.ru, "Код подтверждения Sheasy",
            AppLocale.en, "Your Sheasy verification code");

    private static final Map<AppLocale, String> CODE_BODY = Map.of(
            AppLocale.az, "Sheasy-yə giriş kodunuz: {code}. Kod 10 dəqiqə etibarlıdır. Kodu heç kimə deməyin. "
                    + "Əgər bu siz deyilsinizsə, bu məktubu nəzərə almayın.",
            AppLocale.ru, "Ваш код для входа в Sheasy: {code}. Код действует 10 минут. Никому его не сообщайте. "
                    + "Если это были не вы, просто проигнорируйте письмо.",
            AppLocale.en, "Your Sheasy sign-in code: {code}. It is valid for 10 minutes. Do not share it with anyone. "
                    + "If this was not you, ignore this email.");

    private EmailTemplates() {
    }

    public static EmailMessage signInCode(String to, AppLocale locale, String code) {
        String text = CODE_BODY.get(locale).replace("{code}", code);
        return new EmailMessage(to, CODE_SUBJECT.get(locale), text, "<p>" + escape(text) + "</p>", "sign_in");
    }

    static String escape(String text) {
        return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
    }
}
