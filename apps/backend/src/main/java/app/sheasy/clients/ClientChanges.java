package app.sheasy.clients;

/**
 * Validated {@code PATCH /v1/clients/{id}}. {@code name == null}: unchanged. For phone and notes a {@code null} value
 * clears the column, so the {@code set*} flags tell "sent as null" from "not sent".
 */
public record ClientChanges(String name, boolean setPhone, String phoneNumber, boolean setNotes, String notes) {

    /** Name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "ClientChanges[***]";
    }
}
