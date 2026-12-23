package app.sheasy.clients;

import app.sheasy.appointments.AppointmentService;
import app.sheasy.common.crypto.PiiHasher;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.event.DomainEventPublisher;
import java.time.Clock;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

/** Read, edit and delete clients of one business (CLIENT-01). Another business's client is {@code 404 NOT_FOUND} (rule 9). */
@Service
public class ClientService {

    private final ClientRepository repository;
    private final AppointmentService appointments;
    private final PiiHasher hasher;
    private final DomainEventPublisher events;
    private final Clock clock;

    ClientService(ClientRepository repository, AppointmentService appointments, PiiHasher hasher, DomainEventPublisher events,
                  Clock clock) {
        this.repository = repository;
        this.appointments = appointments;
        this.hasher = hasher;
        this.events = events;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public Paged<ClientView> list(UUID businessId, String query, int page, int size) {
        return repository.list(businessId, query, page, size, clock.instant());
    }

    /** @throws ApiException {@code 404 NOT_FOUND} */
    @Transactional(readOnly = true)
    public ClientView get(UUID businessId, UUID clientId) {
        return repository.find(businessId, clientId, clock.instant()).orElseThrow(ClientService::notFound);
    }

    /**
     * Not transactional on purpose: the update is one statement, and after a unique violation inside a transaction
     * PostgreSQL would refuse the lookup of the other client that {@code details.clientId} needs.
     *
     * @throws ApiException {@code 404 NOT_FOUND}, {@code 409 CLIENT_PHONE_EXISTS}
     */
    public ClientView update(UUID businessId, UUID clientId, ClientChanges changes) {
        try {
            if (!repository.update(businessId, clientId, changes, clock.instant())) {
                throw notFound();
            }
        } catch (DuplicateKeyException e) {
            UUID other = repository.findIdByPhone(businessId, changes.phoneNumber()).orElseThrow(() -> e);
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CLIENT_PHONE_EXISTS, "Phone belongs to another client",
                    Map.of("clientId", other.toString()));
        }
        return get(businessId, clientId);
    }

    /**
     * CLIENT-02 rule 10: all or nothing, after the per-business lock that every appointment write takes, so no appointment
     * gets this client in between.
     *
     * @throws ApiException {@code 404 NOT_FOUND}, {@code 409 CLIENT_HAS_APPOINTMENTS}
     */
    @Transactional(isolation = Isolation.READ_COMMITTED)
    public void delete(UUID businessId, UUID actorUserId, UUID clientId) {
        appointments.lockBusiness(businessId);
        repository.lock(businessId, clientId);
        Instant now = clock.instant();
        ClientView client = repository.find(businessId, clientId, now).orElseThrow(ClientService::notFound);
        if (client.nextAppointmentAt() != null) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.CLIENT_HAS_APPOINTMENTS, "The client has a future appointment");
        }
        repository.delete(businessId, clientId, hasher.hash(client.phoneNumber()), now);
        events.publish(businessId, actorUserId, "client.deleted", clientId, Map.of());
    }

    /** @throws ApiException {@code 404 NOT_FOUND} */
    @Transactional(readOnly = true)
    public Paged<AppointmentView> appointments(UUID businessId, UUID clientId, int page, int size) {
        if (!repository.exists(businessId, clientId)) {
            throw notFound();
        }
        return repository.appointments(businessId, clientId, page, size);
    }

    private static ApiException notFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Client not found");
    }
}
