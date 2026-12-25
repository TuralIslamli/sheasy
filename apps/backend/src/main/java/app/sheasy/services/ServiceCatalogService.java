package app.sheasy.services;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.event.DomainEventPublisher;
import java.math.BigDecimal;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Services with prices (SERVICE-01). Existing appointments keep their own snapshot of name, duration and price, so
 * nothing here touches {@code appointments}. The unique index on {@code (business_id, az_fold(name))} (D-70) among non-deleted
 * rows decides name conflicts, so parallel requests cannot both succeed.
 */
@Service
public class ServiceCatalogService {

    private final ServiceRepository repository;
    private final DomainEventPublisher events;
    private final Clock clock;

    ServiceCatalogService(ServiceRepository repository, DomainEventPublisher events, Clock clock) {
        this.repository = repository;
        this.events = events;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public List<ServiceView> list(UUID businessId, boolean activeOnly) {
        return repository.list(businessId, activeOnly);
    }

    /** A non-deleted service of the business, active or not; used by appointments (APPT-01 rule 2). */
    public Optional<ServiceView> find(UUID businessId, UUID id) {
        return repository.find(businessId, id);
    }

    /** @throws ApiException {@code 409 SERVICE_NAME_EXISTS} */
    @Transactional
    public ServiceView create(UUID businessId, UUID actorUserId, ServiceChanges values) {
        // FB-05: the appointment's business lock first, as in POST /v1/appointments; else its FK key-share lock on
        // businesses waits for an appointment that waits for this name in the unique index (deadlock).
        repository.lockBusiness(businessId);
        UUID id = UUID.randomUUID();
        try {
            repository.insert(businessId, id, values, clock.instant());
        } catch (DuplicateKeyException e) {
            throw nameExists();
        }
        // The name is not an event property (D-59).
        events.publish(businessId, actorUserId, "service.created", id, Map.of("durationMinutes", values.durationMinutes(),
                "priceAmount", values.priceAmount().toPlainString()));
        return repository.find(businessId, id).orElseThrow();
    }

    /**
     * FB-05: the id of the non-deleted service with this name (case-insensitive, active or not), created active when
     * there is none, hidden from the public page (D-107). An existing service is not changed. Runs in the appointment's
     * transaction, after its business lock. At most 2 attempts of insert → select: the conflicting row can be renamed or
     * soft-deleted in between (same pattern as {@code ClientResolver.findOrCreate}).
     *
     * @throws IllegalStateException both attempts found neither a free name nor the conflicting row ({@code 500}, rolled back)
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public UUID findOrCreateForAppointment(UUID businessId, UUID actorUserId, String name, int durationMinutes, BigDecimal priceAmount) {
        BigDecimal price = priceAmount.setScale(2);
        for (int attempt = 0; attempt < 2; attempt++) {
            UUID id = UUID.randomUUID();
            if (repository.insertIfAbsent(businessId, id, name, durationMinutes, price, clock.instant())) {
                // The name is not an event property (D-59).
                events.publish(businessId, actorUserId, "service.created", id, Map.of("durationMinutes", durationMinutes,
                        "priceAmount", price.toPlainString()));
                return id;
            }
            Optional<UUID> existing = repository.findIdByName(businessId, name);
            if (existing.isPresent()) {
                return existing.get();
            }
        }
        throw new IllegalStateException("Service name conflict did not resolve after 2 attempts");
    }

    /** @throws ApiException {@code 404 NOT_FOUND} (another master's or deleted service), {@code 409 SERVICE_NAME_EXISTS} */
    @Transactional
    public ServiceView update(UUID businessId, UUID id, ServiceChanges values) {
        try {
            return repository.update(businessId, id, values, clock.instant()).orElseThrow(ServiceCatalogService::notFound);
        } catch (DuplicateKeyException e) {
            throw nameExists();
        }
    }

    /** @throws ApiException {@code 404 NOT_FOUND} */
    @Transactional
    public void delete(UUID businessId, UUID id) {
        if (!repository.softDelete(businessId, id, clock.instant())) {
            throw notFound();
        }
    }

    private static ApiException notFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Service not found");
    }

    private static ApiException nameExists() {
        return new ApiException(HttpStatus.CONFLICT, ErrorCode.SERVICE_NAME_EXISTS, "Service name already exists");
    }
}
