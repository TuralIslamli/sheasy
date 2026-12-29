package app.sheasy.appointments.api;

import app.sheasy.appointments.AppointmentChanges;
import app.sheasy.appointments.FieldErrors;
import app.sheasy.appointments.api.CreateAppointmentRequest.NewClientInput;
import app.sheasy.common.error.ApiException;
import io.swagger.v3.oas.annotations.media.Schema;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/**
 * {@code UpdateAppointmentRequest} (APPT-01 rule 7). Partial update: an absent property is unchanged; {@code serviceId}
 * ({@code null} = custom service) and {@code notes} ({@code null} clears them) may be sent as {@code null}, every other
 * property may not. At most one of {@code clientId} / {@code client} (TECH-56).
 */
@Schema(description = "Partial update: an absent property is unchanged. At most one of `clientId` / `client`; both → 400 VALIDATION_ERROR {field: client, code: format}. "
        + "`clientId: null` or `client: null` → 400 VALIDATION_ERROR {code: required} on that field.")
public class UpdateAppointmentRequest extends AppointmentRequest {

    private NewClientInput client;
    private UUID serviceId;
    private String notes;

    public NewClientInput getClient() {
        return client;
    }

    public void setClient(NewClientInput client) {
        this.client = client;
        present.add("client");
    }

    @Schema(nullable = true, description = "`null` = custom service. A new service re-applies its name, duration and price for the properties not sent.")
    public UUID getServiceId() {
        return serviceId;
    }

    public void setServiceId(UUID serviceId) {
        this.serviceId = serviceId;
        present.add("serviceId");
    }

    @Schema(nullable = true, maxLength = 500, description = "`null` clears the notes.")
    public String getNotes() {
        return notes;
    }

    public void setNotes(String notes) {
        this.notes = notes;
        present.add("notes");
    }

    /**
     * @param now the application clock, for the range of {@code startsAt}
     * @throws ApiException {@code 400 VALIDATION_ERROR}: an empty body, or one {@code details.fields} entry per invalid property
     */
    AppointmentChanges toChanges(Instant now) {
        FieldErrors errors = new FieldErrors();
        if (present.isEmpty()) {
            throw errors.toException();
        }
        if (present.contains("clientId") && getClientId() == null) {
            errors.add("clientId", "required");
        }
        String clientName = null;
        String clientPhone = null;
        if (client != null) {
            if (getClientId() != null) {
                errors.add("client", "format");
            }
            clientName = client.validName(errors);
            clientPhone = client.validPhone(errors);
        } else if (present.contains("client")) {
            errors.add("client", "required");
        }
        String serviceName = validServiceName(errors, true);
        Integer duration = validDuration(errors, true);
        BigDecimal price = validPrice(errors, true);
        Instant startsAt = validStartsAt(errors, true, now);
        if (notesTooLong(notes)) {
            errors.add("notes", "too_long");
        }
        if (!errors.isEmpty()) {
            throw errors.toException();
        }
        return new AppointmentChanges(getClientId(), clientName, clientPhone, present.contains("serviceId"), serviceId, serviceName,
                duration, price, startsAt, present.contains("notes"), notes, overlapAllowed());
    }

    /** Client name, phone and notes are PII (SECURITY.md): never printed. */
    @Override
    public String toString() {
        return "UpdateAppointmentRequest[***]";
    }
}
