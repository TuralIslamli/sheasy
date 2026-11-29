package app.sheasy.common;

import static org.assertj.core.api.Assertions.assertThat;

import app.sheasy.common.logging.PiiMasker;
import app.sheasy.common.logging.SafeThrowable;
import org.junit.jupiter.api.Test;

class PiiMaskerTest {

    @Test
    void masksAzPhoneKeepingFirstSixAndLastFour() {
        assertThat(PiiMasker.maskPhone("+994501234567")).isEqualTo("+99450***4567");
    }

    @Test
    void unknownFormatIsFullyMasked() {
        assertThat(PiiMasker.maskPhone("0501234567")).isEqualTo("***");
        assertThat(PiiMasker.maskPhone("")).isEqualTo("***");
        assertThat(PiiMasker.maskPhone(null)).isNull();
    }

    @Test
    void masksEmailKeepingFirstCharacterAndDomain() {
        assertThat(PiiMasker.maskEmail("aynur@gmail.com")).isEqualTo("a***@gmail.com");
        assertThat(PiiMasker.maskEmail("a@sheasy.az")).isEqualTo("a***@sheasy.az");
        assertThat(PiiMasker.maskEmail("x9k2@privaterelay.appleid.com")).isEqualTo("x***@privaterelay.appleid.com");
    }

    @Test
    void notAnEmailIsFullyMasked() {
        assertThat(PiiMasker.maskEmail("aynur")).isEqualTo("***");
        assertThat(PiiMasker.maskEmail("@gmail.com")).isEqualTo("***");
        assertThat(PiiMasker.maskEmail("aynur@")).isEqualTo("***");
        assertThat(PiiMasker.maskEmail(null)).isNull();
    }

    @Test
    void safeThrowableHasClassesAndFramesButNoMessages() {
        Exception ex = new IllegalStateException("phone +994501234567", new IllegalArgumentException("Aysel"));
        String described = SafeThrowable.describe(ex);
        assertThat(described).contains("java.lang.IllegalStateException").contains("Caused by: java.lang.IllegalArgumentException")
                .contains("\tat ").doesNotContain("+994501234567").doesNotContain("Aysel");
    }
}
