package app.sheasy.clients.api;

import app.sheasy.clients.ClientChanges;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.text.PersonName;
import io.swagger.v3.oas.annotations.media.Schema;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;

/**
 * {@code UpdateClientRequest} (CLIENT-01 rule 7). Partial update: an absent property is unchanged, {@code phoneNumber}
 * and {@code notes} sent as {@code null} are cleared, so the setters record which properties were present. Wrong JSON
 * types and malformed bodies are rejected by Jackson ({@code 400 VALIDATION_ERROR}); the value rules are in {@link #toChanges()}.
 */
public class UpdateClientRequest {

    private static final Pattern PHONE = Pattern.compile("^\\+994[0-9]{9}$");

    private final Set<String> present = new HashSet<>();
    private String name;
    private String phoneNumber;
    private String notes;

    @Schema(minLength = 2, maxLength = 60, description = "Trimmed, inner whitespace collapsed; any visible characters (letters, digits, brackets, punctuation, emoji), 2–60 code points (Tural 22.12).")
    public String getName() {
        return name;
    }

    public void setName(String name) {
        this.name = name;
        present.add("name");
    }

    @Schema(nullable = true, pattern = "^\\+994[0-9]{9}$", description = "`null` clears the phone.")
    public String getPhoneNumber() {
        return phoneNumber;
    }

    public void setPhoneNumber(String phoneNumber) {
        this.phoneNumber = phoneNumber;
        present.add("phoneNumber");
    }

    @Schema(nullable = true, maxLength = 1000, description = "`null` clears the notes.")
    public String getNotes() {
        return notes;
    }

    public void setNotes(String notes) {
        this.notes = notes;
        present.add("notes");
    }

    /** @throws ApiException {@code 400 VALIDATION_ERROR}: an empty body, or one {@code details.fields} entry per invalid property */
    ClientChanges toChanges() {
        List<Map<String, String>> errors = new ArrayList<>();
        if (present.isEmpty()) {
            throw invalid(errors);
        }
        String validName = null;
        if (present.contains("name")) {
            if (name == null) {
                error(errors, "name", "required");
            } else {
                validName = PersonName.normalize(name);
                String violation = PersonName.clientViolation(validName);
                if (violation != null) {
                    error(errors, "name", violation);
                }
            }
        }
        if (present.contains("phoneNumber") && phoneNumber != null && !PHONE.matcher(phoneNumber).matches()) {
            error(errors, "phoneNumber", "pattern");
        }
        // Codepoints, not UTF-16 units: the column limit is characters.
        if (notes != null && notes.codePointCount(0, notes.length()) > 1000) {
            error(errors, "notes", "too_long");
        }
        if (!errors.isEmpty()) {
            throw invalid(errors);
        }
        return new ClientChanges(validName, present.contains("phoneNumber"), phoneNumber, present.contains("notes"), notes);
    }

    private static void error(List<Map<String, String>> errors, String field, String code) {
        Map<String, String> entry = new LinkedHashMap<>();
        entry.put("field", field);
        entry.put("code", code);
        errors.add(entry);
    }

    private static ApiException invalid(List<Map<String, String>> errors) {
        Map<String, Object> details = errors.isEmpty() ? null : Map.of("fields", List.copyOf(errors));
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.VALIDATION_ERROR, "Request is invalid", details);
    }

    /** Name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "UpdateClientRequest[***]";
    }
}
