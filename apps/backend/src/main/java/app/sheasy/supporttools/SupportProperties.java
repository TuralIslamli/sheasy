package app.sheasy.supporttools;

import java.util.List;
import java.util.regex.Pattern;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Support port (specs/support-tools.md §2.4 rules 1 and 4): {@code SUPPORT_ENABLED}, {@code SUPPORT_PORT},
 * {@code SUPPORT_ACTORS}. {@code SUPPORT_ACTORS} is required in {@code stg}/{@code prod} (RequiredConfigGuard); every
 * name must match {@link #ACTOR}, otherwise startup fails.
 */
@ConfigurationProperties("sheasy.support")
public record SupportProperties(boolean enabled, int port, List<String> actors) {

    public static final Pattern ACTOR = Pattern.compile("^[a-z][a-z0-9_-]{1,31}$");

    public SupportProperties {
        actors = actors == null ? List.of()
                : actors.stream().map(String::trim).filter(name -> !name.isEmpty()).toList();
        if (actors.stream().anyMatch(name -> !ACTOR.matcher(name).matches())) {
            // Names only, no values printed (the guard style of RequiredConfigGuard).
            throw new IllegalStateException("SUPPORT_ACTORS: every name must match " + ACTOR.pattern());
        }
    }
}
