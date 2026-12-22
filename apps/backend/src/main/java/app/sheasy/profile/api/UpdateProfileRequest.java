package app.sheasy.profile.api;

import app.sheasy.common.text.ControlCharacters;
import app.sheasy.common.text.PersonName;
import app.sheasy.profile.ProfileChanges;
import app.sheasy.profile.Sector;
import app.sheasy.profile.SlugService;
import io.swagger.v3.oas.annotations.media.ArraySchema;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.text.Normalizer;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * {@code UpdateProfileRequest}. Partial update: a property that is absent is unchanged, and {@code displayName: null}
 * clears the name, so the setters record which properties were present (a record cannot tell the two apart). Shape
 * errors (unknown sector, {@code null} sector element, more than 10 sectors) are Bean Validation / Jackson errors; the
 * value rules of PROFILE-01 (normalization, name and phone format, duplicates, allowed values) are in {@link #toChanges()}.
 * Both end in {@code 400 VALIDATION_ERROR}. Annotations are on the getters so that springdoc and Hibernate Validator read them.
 */
public class UpdateProfileRequest {

    private static final Pattern PHONE = Pattern.compile("^\\+994[0-9]{9}$");
    private static final Set<Integer> BUFFERS = Set.of(0, 5, 10, 15, 20, 30);

    private final Set<String> present = new HashSet<>();
    private String displayName;
    private String contactPhone;
    private List<Sector> sectors;
    private Boolean bookingEnabled;
    private Integer bufferMinutes;
    private Boolean onboardingCompleted;

    @Schema(nullable = true, maxLength = 60, description = "2–60 chars after trim; letters, spaces, - ' . ; null or empty clears. A brand token (same rule as the slug, TECH-17) → 400 VALIDATION_ERROR {field: displayName, code: reserved}; checked only when the name is set. Normalized to NFC first; a zero-width character (U+200B–U+200D, U+2060, U+FEFF) → 400 VALIDATION_ERROR {field: displayName, code: format} (TECH-06).")
    public String getDisplayName() {
        return displayName;
    }

    public void setDisplayName(String displayName) {
        this.displayName = displayName;
        present.add("displayName");
    }

    @Schema(nullable = true, description = "`^\\+994[0-9]{9}$` (any +994 number, not verified); null or empty clears.")
    public String getContactPhone() {
        return contactPhone;
    }

    public void setContactPhone(String contactPhone) {
        this.contactPhone = contactPhone;
        present.add("contactPhone");
    }

    @ArraySchema(maxItems = 10, uniqueItems = true)
    @Size(max = 10)
    public List<@NotNull Sector> getSectors() {
        return sectors;
    }

    public void setSectors(List<Sector> sectors) {
        this.sectors = sectors;
        present.add("sectors");
    }

    public Boolean getBookingEnabled() {
        return bookingEnabled;
    }

    public void setBookingEnabled(Boolean bookingEnabled) {
        this.bookingEnabled = bookingEnabled;
        present.add("bookingEnabled");
    }

    @Schema(allowableValues = {"0", "5", "10", "15", "20", "30"})
    public Integer getBufferMinutes() {
        return bufferMinutes;
    }

    public void setBufferMinutes(Integer bufferMinutes) {
        this.bufferMinutes = bufferMinutes;
        present.add("bufferMinutes");
    }

    @Schema(allowableValues = {"true"})
    public Boolean getOnboardingCompleted() {
        return onboardingCompleted;
    }

    public void setOnboardingCompleted(Boolean onboardingCompleted) {
        this.onboardingCompleted = onboardingCompleted;
        present.add("onboardingCompleted");
    }

    /**
     * Applies PROFILE-01 rules 1–6 and returns the normalized changes.
     *
     * @throws app.sheasy.common.error.ApiException {@code 400 VALIDATION_ERROR}: an empty body (no property present), or
     *         one entry in {@code details.fields} per invalid property
     */
    ProfileChanges toChanges() {
        RequestErrors.Fields errors = new RequestErrors.Fields();
        if (present.isEmpty()) {
            throw errors.toException();
        }
        boolean setName = present.contains("displayName");
        String name = setName ? normalizedName(errors) : null;
        boolean setPhone = present.contains("contactPhone");
        String phone = setPhone ? normalizedPhone(errors) : null;
        List<Sector> sectorList = null;
        if (present.contains("sectors")) {
            if (sectors == null) {
                errors.add("sectors", "required");
            } else if (new HashSet<>(sectors).size() != sectors.size()) {
                errors.add("sectors", "format");
            } else {
                sectorList = List.copyOf(sectors);
            }
        }
        if (present.contains("bookingEnabled") && bookingEnabled == null) {
            errors.add("bookingEnabled", "required");
        }
        if (present.contains("bufferMinutes")) {
            if (bufferMinutes == null) {
                errors.add("bufferMinutes", "required");
            } else if (!BUFFERS.contains(bufferMinutes)) {
                errors.add("bufferMinutes", "enum");
            }
        }
        if (present.contains("onboardingCompleted")) {
            if (onboardingCompleted == null) {
                errors.add("onboardingCompleted", "required");
            } else if (!onboardingCompleted) {
                errors.add("onboardingCompleted", "enum");
            }
        }
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        return new ProfileChanges(setName, name, setPhone, phone, sectorList, bookingEnabled, bufferMinutes,
                present.contains("onboardingCompleted"));
    }

    /**
     * Rule 1: trim, collapse inner whitespace; empty or {@code null} → {@code null}; else 2–60 letters, spaces, . ' -;
     * no brand token (TECH-17, code {@code reserved}). TECH-06: NFC first (so {@code s} + U+0327 is {@code ş}); a
     * zero-width character is {@code format}, like a control character (TECH-10).
     */
    private String normalizedName(RequestErrors.Fields errors) {
        if (displayName == null) {
            return null;
        }
        if (ControlCharacters.zeroWidthPresent(displayName)) {
            errors.add("displayName", "format");
            return null;
        }
        String name = PersonName.normalize(Normalizer.normalize(displayName, Normalizer.Form.NFC));
        if (name.isEmpty()) {
            return null;
        }
        String violation = PersonName.violation(name);
        if (violation != null) {
            errors.add("displayName", violation);
        } else if (SlugService.containsBrandToken(name)) {
            // TECH-17: same brand tokens as the slug; checked only when the name is set, existing names stay.
            errors.add("displayName", "reserved");
        }
        return name;
    }

    /** Rule 2: trim; empty or {@code null} → {@code null}; else {@code ^\+994[0-9]{9}$}. */
    private String normalizedPhone(RequestErrors.Fields errors) {
        if (contactPhone == null) {
            return null;
        }
        String phone = contactPhone.strip();
        if (phone.isEmpty()) {
            return null;
        }
        if (!PHONE.matcher(phone).matches()) {
            errors.add("contactPhone", "pattern");
        }
        return phone;
    }
}
