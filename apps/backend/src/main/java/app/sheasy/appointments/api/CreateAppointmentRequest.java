package app.sheasy.appointments.api;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.appointments.NewAppointment;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.text.PersonName;
import io.swagger.v3.oas.annotations.media.Schema;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;
import java.util.regex.Pattern;

/**
 * {@code CreateAppointmentRequest} (APPT-01 rules 1–4). Exactly one of {@code clientId} / {@code client}; without
 * {@code serviceId} the {@code serviceName} and {@code durationMinutes} are required. A property sent as {@code null}
 * counts as not sent.
 */
@Schema(requiredProperties = {"startsAt"},
        description = "Exactly one of `clientId` / `client`. If `serviceId` is absent, `serviceName` and `durationMinutes` are required.")
public class CreateAppointmentRequest extends AppointmentRequest {

    private NewClientInput client;
    private UUID serviceId;
    private String notes;

    public NewClientInput getClient() {
        return client;
    }

    public void setClient(NewClientInput client) {
        this.client = client;
    }

    public UUID getServiceId() {
        return serviceId;
    }

    public void setServiceId(UUID serviceId) {
        this.serviceId = serviceId;
    }

    @Schema(maxLength = 500)
    public String getNotes() {
        return notes;
    }

    public void setNotes(String notes) {
        this.notes = notes;
    }

    /**
     * @param now the application clock, for the range of {@code startsAt}
     * @throws ApiException {@code 400 VALIDATION_ERROR}: one {@code details.fields} entry per invalid property
     */
    NewAppointment toNew(Instant now) {
        FieldErrors errors = new FieldErrors();
        if (getClientId() == null && client == null) {
            errors.add("client", "required");
        } else if (getClientId() != null && client != null) {
            errors.add("client", "format");
        }
        String clientName = null;
        String clientPhone = null;
        if (client != null) {
            clientName = client.validName(errors);
            clientPhone = client.validPhone(errors);
        }
        if (serviceId == null && getServiceName() == null) {
            errors.add("serviceName", "required");
        }
        if (serviceId == null && getDurationMinutes() == null) {
            errors.add("durationMinutes", "required");
        }
        String serviceName = validServiceName(errors, false);
        Integer duration = validDuration(errors, false);
        BigDecimal price = validPrice(errors, false);
        Instant startsAt = validStartsAt(errors, false, now);
        if (getStartsAt() == null) {
            errors.add("startsAt", "required");
        }
        if (notesTooLong(notes)) {
            errors.add("notes", "too_long");
        }
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        return new NewAppointment(getClientId(), clientName, clientPhone, serviceId, serviceName, duration, price, startsAt, notes,
                overlapAllowed());
    }

    /** {@code NewClientInput}: name and phone of a client that is found by phone or created (CLIENT-01 rule 1). */
    @Schema(name = "NewClientInput", requiredProperties = {"name"})
    public static class NewClientInput {

        private static final Pattern PHONE = Pattern.compile("^\\+994[0-9]{9}$");

        private String name;
        private String phoneNumber;

        @Schema(minLength = 2, maxLength = 60, description = "Trimmed, inner whitespace collapsed; any visible characters (letters, digits, brackets, punctuation, emoji), 2–60 code points (Tural 22.12).")
        public String getName() {
            return name;
        }

        public void setName(String name) {
            this.name = name;
        }

        @Schema(nullable = true, pattern = "^\\+994[0-9]{9}$", example = "+994501234567")
        public String getPhoneNumber() {
            return phoneNumber;
        }

        public void setPhoneNumber(String phoneNumber) {
            this.phoneNumber = phoneNumber;
        }

        String validName(FieldErrors errors) {
            if (name == null) {
                errors.add("client.name", "required");
                return null;
            }
            String normalized = PersonName.normalize(name);
            String violation = PersonName.clientViolation(normalized);
            if (violation != null) {
                errors.add("client.name", violation);
                return null;
            }
            return normalized;
        }

        String validPhone(FieldErrors errors) {
            if (phoneNumber != null && !PHONE.matcher(phoneNumber).matches()) {
                errors.add("client.phoneNumber", "pattern");
                return null;
            }
            return phoneNumber;
        }

        /** Name and phone are PII (SECURITY.md): never printed. */
        @Override
        public String toString() {
            return "NewClientInput[***]";
        }
    }

    /** Client name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "CreateAppointmentRequest[***]";
    }
}
