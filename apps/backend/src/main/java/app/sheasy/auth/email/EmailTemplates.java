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

    private static final Map<AppLocale, String> CHANGE_CURRENT_SUBJECT = Map.of(
            AppLocale.az, "Sheasy: e-poçtun dəyişdirilməsi",
            AppLocale.ru, "Sheasy: смена e-mail",
            AppLocale.en, "Sheasy: change of your email");

    private static final Map<AppLocale, String> CHANGE_CURRENT_BODY = Map.of(
            AppLocale.az, "Hesabınızın e-poçtunu {newEmailMasked} ünvanına dəyişmək üçün kod: {code}. Kod 10 dəqiqə etibarlıdır. "
                    + "Əgər bunu siz etmirsinizsə, kodu heç kimə deməyin və tətbiqdə Ayarlar → «Bütün cihazlardan çıx» seçin.",
            AppLocale.ru, "Код для смены e-mail вашего аккаунта на {newEmailMasked}: {code}. Код действует 10 минут. "
                    + "Если это не вы, никому не сообщайте код и выберите в приложении Настройки → «Выйти на всех устройствах».",
            AppLocale.en, "Code to change your account email to {newEmailMasked}: {code}. It is valid for 10 minutes. "
                    + "If this was not you, do not share the code and choose Settings → “Log out on all devices” in the app.");

    private static final Map<AppLocale, String> CHANGE_NEW_SUBJECT = Map.of(
            AppLocale.az, "Sheasy: yeni e-poçtun təsdiqi",
            AppLocale.ru, "Sheasy: подтверждение нового e-mail",
            AppLocale.en, "Sheasy: confirm your new email");

    private static final Map<AppLocale, String> CHANGE_NEW_BODY = Map.of(
            AppLocale.az, "Yeni e-poçtu təsdiqləmək üçün kod: {code}. Kod 10 dəqiqə etibarlıdır. "
                    + "Əgər bu siz deyilsinizsə, bu məktubu nəzərə almayın.",
            AppLocale.ru, "Код для подтверждения нового e-mail: {code}. Код действует 10 минут. "
                    + "Если это были не вы, проигнорируйте письмо.",
            AppLocale.en, "Code to confirm your new email: {code}. It is valid for 10 minutes. "
                    + "If this was not you, ignore this email.");

    private static final Map<AppLocale, String> CHANGED_SUBJECT = Map.of(
            AppLocale.az, "Sheasy hesabınızın e-poçtu dəyişdirildi",
            AppLocale.ru, "E-mail вашего аккаунта Sheasy изменён",
            AppLocale.en, "The email of your Sheasy account was changed");

    private static final Map<AppLocale, String> CHANGED_BODY = Map.of(
            AppLocale.az, "Hesabınızın e-poçtu {newEmailMasked} ünvanına dəyişdirildi. "
                    + "Əgər bunu siz etməmisinizsə, dərhal bizə yazın: {supportEmail}.",
            AppLocale.ru, "E-mail вашего аккаунта изменён на {newEmailMasked}. Если это были не вы, срочно напишите нам: {supportEmail}.",
            AppLocale.en, "Your account email was changed to {newEmailMasked}. If this was not you, write to us right away: {supportEmail}.");

    private static final Map<AppLocale, String> SET_BY_SUPPORT_SUBJECT = Map.of(
            AppLocale.az, "Sheasy hesabınızın e-poçtu bu ünvana dəyişdirildi",
            AppLocale.ru, "E-mail вашего аккаунта Sheasy изменён на этот адрес",
            AppLocale.en, "The email of your Sheasy account was changed to this address");

    private static final Map<AppLocale, String> SET_BY_SUPPORT_BODY = Map.of(
            AppLocale.az, "Dəstək xidmətinə müraciətiniz əsasında Sheasy hesabınızın e-poçtu bu ünvana dəyişdirildi. "
                    + "Bütün cihazlarda hesabdan çıxış edildi. Tətbiqdə bu ünvana göndərilən kodla daxil olun. "
                    + "Əgər dəstəyə müraciət etməmisinizsə, dərhal bizə yazın: {supportEmail}.",
            AppLocale.ru, "По вашему обращению в поддержку e-mail аккаунта Sheasy изменён на этот адрес. "
                    + "Выполнен выход на всех устройствах. Войдите в приложение по коду, который придёт на этот адрес. "
                    + "Если вы не обращались в поддержку, срочно напишите нам: {supportEmail}.",
            AppLocale.en, "Following your request to support, the email of your Sheasy account was changed to this address. "
                    + "You were signed out on all devices. Sign in to the app with a code sent to this address. "
                    + "If you did not contact support, write to us right away: {supportEmail}.");

    private static final Map<AppLocale, String> DELETE_SUBJECT = Map.of(
            AppLocale.az, "Sheasy hesabının silinməsi",
            AppLocale.ru, "Удаление аккаунта Sheasy",
            AppLocale.en, "Deleting your Sheasy account");

    private static final Map<AppLocale, String> DELETE_BODY = Map.of(
            AppLocale.az, "Hesabınızı silmək üçün kod: {code}. Kod 10 dəqiqə etibarlıdır. Hesab silindikdən sonra məlumatları "
                    + "bərpa etmək mümkün olmayacaq. Əgər bu siz deyilsinizsə, bu məktubu nəzərə almayın.",
            AppLocale.ru, "Код для удаления аккаунта: {code}. Код действует 10 минут. После удаления данные восстановить нельзя. "
                    + "Если это были не вы, проигнорируйте письмо.",
            AppLocale.en, "Code to delete your account: {code}. It is valid for 10 minutes. After deletion your data cannot be "
                    + "restored. If this was not you, ignore this email.");

    private EmailTemplates() {
    }

    public static EmailMessage signInCode(String to, AppLocale locale, String code) {
        String text = CODE_BODY.get(locale).replace("{code}", code);
        return new EmailMessage(to, CODE_SUBJECT.get(locale), text, "<p>" + escape(text) + "</p>", "sign_in");
    }

    /** Step 1 of the email change: to the CURRENT address, with the masked new one (release-1 §9, tag {@code email_change_current}). */
    public static EmailMessage emailChangeCurrent(String to, AppLocale locale, String code, String newEmailMasked) {
        return message(to, CHANGE_CURRENT_SUBJECT.get(locale),
                CHANGE_CURRENT_BODY.get(locale).replace("{code}", code).replace("{newEmailMasked}", newEmailMasked),
                "email_change_current");
    }

    /** Step 2 of the email change: to the NEW address (tag {@code email_change_new}). */
    public static EmailMessage emailChangeNew(String to, AppLocale locale, String code) {
        return message(to, CHANGE_NEW_SUBJECT.get(locale), CHANGE_NEW_BODY.get(locale).replace("{code}", code),
                "email_change_new");
    }

    /** Code to confirm account deletion (PROFILE-04, {@code email_delete_*}, tag {@code account_deletion}). */
    public static EmailMessage accountDeletion(String to, AppLocale locale, String code) {
        return message(to, DELETE_SUBJECT.get(locale), DELETE_BODY.get(locale).replace("{code}", code), "account_deletion");
    }

    /** Notice to the OLD address after the change (tag {@code email_changed}); no code. */
    public static EmailMessage emailChanged(String to, AppLocale locale, String newEmailMasked, String supportEmail) {
        return message(to, CHANGED_SUBJECT.get(locale),
                CHANGED_BODY.get(locale).replace("{newEmailMasked}", newEmailMasked).replace("{supportEmail}", supportEmail),
                "email_changed");
    }

    /** Notice to the NEW address after a change by support (specs/support-tools.md §8, tag {@code email_set_by_support}); no code, no link. */
    public static EmailMessage emailSetBySupport(String to, AppLocale locale, String supportEmail) {
        return message(to, SET_BY_SUPPORT_SUBJECT.get(locale), SET_BY_SUPPORT_BODY.get(locale).replace("{supportEmail}", supportEmail),
                "email_set_by_support");
    }

    private static EmailMessage message(String to, String subject, String text, String tag) {
        return new EmailMessage(to, subject, text, "<p>" + escape(text) + "</p>", tag);
    }

    static String escape(String text) {
        return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
    }
}
