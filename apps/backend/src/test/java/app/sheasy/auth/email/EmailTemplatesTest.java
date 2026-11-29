package app.sheasy.auth.email;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.auth.AppLocale;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;

/** release-1 §9 {@code email_code_*}: code only in the body, «if this was not you» line in every language. */
class EmailTemplatesTest {

    @ParameterizedTest
    @EnumSource(AppLocale.class)
    void codeIsInBodyOnly(AppLocale locale) {
        EmailMessage message = EmailTemplates.signInCode("aynur@gmail.com", locale, "042917");
        assertThat(message.subject()).doesNotContain("042917").contains("Sheasy");
        assertThat(message.textBody()).contains("042917").contains("10");
        assertThat(message.htmlBody()).contains("042917");
        assertThat(message.toString()).doesNotContain("aynur").doesNotContain("042917");
    }
}
