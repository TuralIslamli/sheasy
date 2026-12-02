package app.sheasy.profile;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;

/** Leyla PROFILE-02 F-3: reserved lists are lower-cased and must keep the base words. */
class SlugReservedConfigTest {

    private static final Set<String> BASE = Set.of("sheasy", "birbank", "kapitalbank", "birpay", "admin", "api", "support");

    private static SlugService service(Set<String> reserved, List<String> prefixes) {
        return new SlugService(null, null, null, null, reserved, prefixes);
    }

    @Test
    void entriesAreLowerCasedAndStripped() {
        SlugService slugs = service(Set.of(" SHEASY", "Birbank", "KapitalBank ", "BIRPAY", "Admin", "API", "Support", "Blog"),
                List.of("Support-", " SHEASY-"));
        assertThat(slugs.isReserved("blog")).isTrue();
        assertThat(slugs.isReserved("admin")).isTrue();
        assertThat(slugs.isReserved("support-team")).isTrue();
        assertThat(slugs.isReserved("aynur-nails")).isFalse();
    }

    @Test
    void emptyListsOrMissingBaseWordsFailStartup() {
        assertThatThrownBy(() -> service(Set.of(), List.of("sheasy-"))).isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> service(BASE, List.of())).isInstanceOf(IllegalStateException.class);
        for (String word : BASE) {
            Set<String> withoutOne = new java.util.HashSet<>(BASE);
            withoutOne.remove(word);
            assertThatThrownBy(() -> service(withoutOne, List.of("sheasy-"))).as(word).isInstanceOf(IllegalStateException.class);
        }
    }
}
