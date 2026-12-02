package app.sheasy.booking;

import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * {@code ALLOWED_MOBILE_PREFIXES} for the client phone of an online booking (BOOKING-02 rule 3, release-1 §6.1). Checked
 * at startup like the reserved slugs: an empty list or an entry that is not two digits fails the start.
 */
@Component
public class MobilePrefixes {

    private final Set<String> prefixes;

    public MobilePrefixes(@Value("${sheasy.phone.allowed-mobile-prefixes}") List<String> prefixes) {
        this.prefixes = prefixes.stream().map(String::strip).collect(Collectors.toUnmodifiableSet());
        if (this.prefixes.isEmpty() || !this.prefixes.stream().allMatch(p -> p.matches("^[0-9]{2}$"))) {
            throw new IllegalStateException("sheasy.phone.allowed-mobile-prefixes must be a non-empty list of two-digit prefixes");
        }
    }

    /** @param phone a valid {@code +994XXXXXXXXX} number */
    public boolean allows(String phone) {
        return prefixes.contains(phone.substring(4, 6));
    }
}
