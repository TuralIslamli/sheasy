package app.sheasy.appointments;

import app.sheasy.clients.AppointmentView;
import app.sheasy.clients.ClientResolver;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.common.text.PersonName;
import app.sheasy.common.text.TextFold;
import app.sheasy.config.TimeConfig;
import app.sheasy.event.DomainEventPublisher;
import app.sheasy.services.ServiceCatalogService;
import app.sheasy.services.ServiceView;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Consumer;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Manual appointments of the master (APPT-01). Every write takes the per-business lock first, so the overlap check that
 * follows sees every committed appointment and parallel requests (also online bookings later) cannot both take a slot.
 * Writes run at READ COMMITTED: {@link ClientResolver#findOrCreate} relies on a new snapshot per statement.
 * Another business's client, service or appointment is never visible: all lookups are scoped by {@code businessId}.
 */
@Service
public class AppointmentService {

    /** TECH-44 (Leyla PROFILE-05 F-1, D-45): technical, not a tariff limit; ~100 days fully booked at 20 a day. */
    public static final int FUTURE_LIMIT = 2000;
    /** TECH-44, Leyla F-1: most rows one {@code GET /v1/appointments} returns; past and cancelled rows are not capped elsewhere. */
    public static final int LIST_LIMIT = 5000;

    private final AppointmentRepository repository;
    private final ClientResolver clients;
    private final ServiceCatalogService services;
    private final DomainEventPublisher events;
    private final Clock clock;

    AppointmentService(AppointmentRepository repository, ClientResolver clients, ServiceCatalogService services,
                       DomainEventPublisher events, Clock clock) {
        this.repository = repository;
        this.clients = clients;
        this.services = services;
        this.events = events;
        this.clock = clock;
    }

    /**
     * Rule 9: {@code from} and {@code to} are local dates (Asia/Baku), both inclusive; an empty {@code statuses} means all.
     * {@code unseen} is {@code null}, {@code "true"} or {@code "false"} (BOOK-04 S6).
     * More than {@link #LIST_LIMIT} rows → {@code {field: to, code: range_too_large}}.
     *
     * @throws ApiException {@code 400 VALIDATION_ERROR}
     */
    @Transactional(readOnly = true)
    public List<AppointmentView> list(UUID businessId, LocalDate from, LocalDate to, String statuses, String unseen) {
        // Years outside 2000-2100 are not data; the bound keeps the instant arithmetic far from overflow.
        if (from.getYear() < 2000 || from.getYear() > 2100) {
            throw FieldErrors.invalid("from", from.getYear() < 2000 ? "min" : "max");
        }
        if (to.getYear() < 2000 || to.getYear() > 2100) {
            throw FieldErrors.invalid("to", to.getYear() < 2000 ? "min" : "max");
        }
        if (to.isBefore(from)) {
            throw FieldErrors.invalid("to", "min");
        }
        if (ChronoUnit.DAYS.between(from, to) > 62) {
            throw FieldErrors.invalid("to", "max");
        }
        if (unseen != null && !unseen.equals("true") && !unseen.equals("false")) {
            throw FieldErrors.invalid("unseen", "format");
        }
        List<AppointmentView> items = repository.list(businessId, from.atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant(),
                to.plusDays(1).atStartOfDay(TimeConfig.BUSINESS_ZONE).toInstant(), statusFilter(statuses),
                "true".equals(unseen), LIST_LIMIT + 1);
        if (items.size() > LIST_LIMIT) {
            throw FieldErrors.invalid("to", "range_too_large");
        }
        return items;
    }

    /**
     * BOOK-04 S2–S4: the master has seen an online booking. No business lock and no domain event.
     *
     * @throws ApiException {@code 404 NOT_FOUND}
     */
    @Transactional
    public void markSeen(UUID businessId, UUID id) {
        if (!repository.markSeen(businessId, id, clock.instant()) && repository.find(businessId, id).isEmpty()) {
            throw notFound();
        }
    }

    /** Streams scheduled appointments with {@code startsAt} in {@code [from, to)}, sorted by {@code startsAt} (PROFILE-05 conflicts). */
    @Transactional(readOnly = true)
    public void forEachScheduled(UUID businessId, Instant from, Instant to, Consumer<ScheduledAppointment> action) {
        repository.forEachScheduled(businessId, from, to, action);
    }

    /** Non-cancelled appointments of any source that overlap {@code [from, to)} (release-1 §6.12 step 4). */
    @Transactional(readOnly = true)
    public List<BusyTime> busy(UUID businessId, Instant from, Instant to) {
        return repository.conflicts(businessId, from, to, null).stream()
                .map(conflict -> new BusyTime(conflict.startsAt(), conflict.endsAt())).toList();
    }

    /** @throws ApiException {@code 404 NOT_FOUND} */
    @Transactional(readOnly = true)
    public AppointmentView get(UUID businessId, UUID id) {
        return repository.find(businessId, id).orElseThrow(AppointmentService::notFound);
    }

    /**
     * @throws ApiException {@code 404 CLIENT_NOT_FOUND} (another business's {@code clientId}), {@code 404 SERVICE_NOT_FOUND},
     *         {@code 409 APPOINTMENT_OVERLAP}, {@code 422 APPOINTMENT_LIMIT}
     */
    @Transactional(isolation = Isolation.READ_COMMITTED)
    public AppointmentView create(UUID businessId, UUID actorUserId, NewAppointment input) {
        repository.lockBusiness(businessId);
        Instant now = clock.instant();
        String serviceName = input.serviceName();
        Integer duration = input.durationMinutes();
        BigDecimal price = input.priceAmount();
        // Rule 2: the service gives the defaults, values sent in the request win. Without a service the request carries name and duration.
        if (input.serviceId() != null) {
            ServiceView service = services.find(businessId, input.serviceId()).orElseThrow(AppointmentService::serviceNotFound);
            serviceName = serviceName == null ? service.name() : serviceName;
            duration = duration == null ? Integer.valueOf(service.durationMinutes()) : duration;
            price = price == null ? service.priceAmount() : price;
        }
        price = price == null ? new BigDecimal("0.00") : price;
        UUID clientId = input.clientId();
        if (clientId != null && !repository.clientExists(businessId, clientId)) {
            throw clientNotFound();
        }
        // TECH-51: the request's own 404s come before the cap.
        if (input.startsAt().isAfter(now)) {
            checkFutureLimit(businessId, now);
        }
        if (clientId == null) {
            clientId = clients.findOrCreate(businessId, input.clientName(), input.clientPhone());
        }
        Instant endsAt = input.startsAt().plus(duration, ChronoUnit.MINUTES);
        checkOverlap(businessId, input.startsAt(), endsAt, null, input.allowOverlap());
        UUID serviceId = input.serviceId();
        // FB-05: a custom service is saved to the services list (only within the service range 15-480, step 5 already holds).
        if (serviceId == null && duration >= 15 && duration <= 480) {
            serviceId = services.findOrCreateForAppointment(businessId, actorUserId, serviceName, duration, price);
        }
        UUID id = UUID.randomUUID();
        repository.insert(businessId, id, clientId, serviceId, serviceName, duration, price, input.startsAt(), endsAt,
                input.notes(), "manual", null, now);
        clients.onAppointmentCreated(businessId, clientId, now);
        // No name, phone or notes in the properties (D-59).
        events.publish(businessId, actorUserId, "appointment.created", id, Map.of("source", "manual", "durationMinutes", duration));
        return repository.find(businessId, id).orElseThrow();
    }

    /** The per-business lock for a caller that checks more than overlaps before {@link #createOnline} (BOOKING-02). */
    @Transactional(propagation = Propagation.MANDATORY)
    public void lockBusiness(UUID businessId) {
        repository.lockBusiness(businessId);
    }

    /** TECH-44: whether the master already has {@link #FUTURE_LIMIT} scheduled future appointments. Call after {@link #lockBusiness}. */
    @Transactional(propagation = Propagation.MANDATORY)
    public boolean futureLimitReached(UUID businessId, Instant now) {
        return repository.countFuture(businessId, now, FUTURE_LIMIT) >= FUTURE_LIMIT;
    }

    /**
     * BOOKING-02 rules 12–13, in the caller's transaction after {@link #lockBusiness} and the slot check: finds or creates
     * the client by phone, inserts a scheduled online appointment with the service snapshot. A known client keeps its
     * name; a different entered name goes to {@code booked_name}. No domain event here: the caller writes
     * {@code booking.created}.
     *
     * @return the appointment id
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public UUID createOnline(UUID businessId, ServiceView service, String clientName, String clientPhone, Instant startsAt,
                             Instant now) {
        UUID clientId = clients.findOrCreate(businessId, clientName, clientPhone);
        // Names stored before TECH-48 may be in another form (NFD, two spaces, ’) than the entered one.
        String storedName = PersonName.normalize(repository.clientName(businessId, clientId));
        String bookedName = TextFold.fold(storedName).equals(TextFold.fold(clientName)) ? null : clientName;
        UUID id = UUID.randomUUID();
        repository.insert(businessId, id, clientId, service.id(), service.name(), service.durationMinutes(), service.priceAmount(),
                startsAt, startsAt.plus(service.durationMinutes(), ChronoUnit.MINUTES), null, "online", bookedName, now);
        clients.onAppointmentCreated(businessId, clientId, now);
        return id;
    }

    /**
     * @throws ApiException {@code 404 NOT_FOUND}, {@code 404 CLIENT_NOT_FOUND}, {@code 404 SERVICE_NOT_FOUND},
     *         {@code 409 APPOINTMENT_NOT_EDITABLE}, {@code 409 APPOINTMENT_OVERLAP}, {@code 422 APPOINTMENT_LIMIT}
     */
    @Transactional(isolation = Isolation.READ_COMMITTED)
    public AppointmentView update(UUID businessId, UUID id, AppointmentChanges changes) {
        repository.lockBusiness(businessId);
        AppointmentView current = repository.find(businessId, id).orElseThrow(AppointmentService::notFound);
        // Tural 22.12 (AUD-02): the price of a completed appointment can be corrected; everything else stays locked.
        if (AppointmentStatus.completed.name().equals(current.status()) && changes.onlyPrice()) {
            return setPrice(businessId, current, changes.priceAmount());
        }
        if (!AppointmentStatus.scheduled.name().equals(current.status())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.APPOINTMENT_NOT_EDITABLE, "Only a scheduled appointment can be edited");
        }
        UUID clientId = current.clientId();
        if (changes.clientId() != null) {
            if (!repository.clientExists(businessId, changes.clientId())) {
                throw clientNotFound();
            }
            clientId = changes.clientId();
        }
        UUID serviceId = current.serviceId();
        String serviceName = current.serviceName();
        int duration = current.durationMinutes();
        BigDecimal price = current.priceAmount();
        // Rule 7: a new service re-applies its defaults; values sent in the same request win. null = custom: keep the snapshot.
        if (changes.setService()) {
            serviceId = changes.serviceId();
            if (serviceId != null && !serviceId.equals(current.serviceId())) {
                ServiceView service = services.find(businessId, serviceId).orElseThrow(AppointmentService::serviceNotFound);
                serviceName = service.name();
                duration = service.durationMinutes();
                price = service.priceAmount();
            }
        }
        serviceName = changes.serviceName() == null ? serviceName : changes.serviceName();
        duration = changes.durationMinutes() == null ? duration : changes.durationMinutes();
        price = changes.priceAmount() == null ? price : changes.priceAmount();
        Instant startsAt = changes.startsAt() == null ? current.startsAt() : changes.startsAt();
        Instant endsAt = startsAt.plus(duration, ChronoUnit.MINUTES);
        Instant now = clock.instant();
        // A past scheduled appointment moved into the future is one more future appointment (TECH-44).
        if (startsAt.isAfter(now) && !current.startsAt().isAfter(now)) {
            checkFutureLimit(businessId, now);
        }
        // Only a moved or resized appointment is checked: editing the notes of one that was saved with allowOverlap must work.
        if (!startsAt.equals(current.startsAt()) || !endsAt.equals(current.endsAt())) {
            checkOverlap(businessId, startsAt, endsAt, id, changes.allowOverlap());
        }
        // After every refusal: a refused edit creates no client (TECH-56 rule 8).
        if (changes.clientName() != null && !isRepeatedClient(current, changes)) {
            clientId = clients.findOrCreate(businessId, changes.clientName(), changes.clientPhone());
        }
        repository.update(businessId, id, clientId, serviceId, serviceName, duration, price, startsAt, endsAt,
                changes.setNotes() ? changes.notes() : current.notes(), now);
        return repository.find(businessId, id).orElseThrow();
    }

    /**
     * Rule 8. Setting the current status again is {@code 200} without changes, events or timestamps.
     *
     * @throws ApiException {@code 404 NOT_FOUND}, {@code 409 INVALID_STATUS_TRANSITION}
     */
    @Transactional(isolation = Isolation.READ_COMMITTED)
    public AppointmentView changeStatus(UUID businessId, UUID actorUserId, UUID id, AppointmentStatus to, BigDecimal price) {
        repository.lockBusiness(businessId);
        AppointmentView current = repository.find(businessId, id).orElseThrow(AppointmentService::notFound);
        AppointmentStatus from = AppointmentStatus.valueOf(current.status());
        if (from == to) {
            return price == null ? current : setPrice(businessId, current, price);
        }
        Instant now = clock.instant();
        if (!from.canMoveTo(to, !current.startsAt().isAfter(now))) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.INVALID_STATUS_TRANSITION, "Status transition is not allowed",
                    Map.of("from", from.name(), "to", to.name()));
        }
        if (price != null) {
            setPrice(businessId, current, price);
        }
        repository.setStatus(businessId, id, to, now);
        if (to == AppointmentStatus.completed) {
            clients.onAppointmentCompleted(businessId, current.clientId(), current.startsAt());
        } else if (from == AppointmentStatus.completed) {
            clients.onAppointmentUncompleted(businessId, current.clientId());
        }
        events.publish(businessId, actorUserId, "appointment.status_changed", id,
                Map.of("from", from.name(), "to", to.name(), "source", current.source()));
        return repository.find(businessId, id).orElseThrow();
    }

    /** TECH-56 rule 5: without phones, the same name is a resent edit (the response was lost), not a second client. */
    private static boolean isRepeatedClient(AppointmentView current, AppointmentChanges changes) {
        return current.clientId() != null && changes.clientPhone() == null && current.clientPhone() == null
                && PersonName.normalize(current.clientName()).equals(changes.clientName());
    }

    private AppointmentView setPrice(UUID businessId, AppointmentView current, BigDecimal price) {
        repository.update(businessId, current.id(), current.clientId(), current.serviceId(), current.serviceName(),
                current.durationMinutes(), price, current.startsAt(), current.endsAt(), current.notes(), clock.instant());
        return repository.find(businessId, current.id()).orElseThrow();
    }

    /** Rule 9: comma-separated valid statuses; an empty element, an unknown value or a blank filter is {@code 400}. */
    private static EnumSet<AppointmentStatus> statusFilter(String statuses) {
        EnumSet<AppointmentStatus> filter = EnumSet.noneOf(AppointmentStatus.class);
        if (statuses == null) {
            return filter;
        }
        for (String value : statuses.split(",", -1)) {
            try {
                filter.add(AppointmentStatus.valueOf(value));
            } catch (IllegalArgumentException e) {
                throw FieldErrors.invalid("status", "enum");
            }
        }
        return filter;
    }

    private void checkFutureLimit(UUID businessId, Instant now) {
        if (futureLimitReached(businessId, now)) {
            throw new ApiException(HttpStatus.UNPROCESSABLE_CONTENT, ErrorCode.APPOINTMENT_LIMIT, "Too many future appointments");
        }
    }

    /** Rule 5. Details carry ids and times only, never client data. */
    private void checkOverlap(UUID businessId, Instant startsAt, Instant endsAt, UUID exceptId, boolean allowOverlap) {
        if (allowOverlap) {
            return;
        }
        List<AppointmentRepository.Conflict> conflicts = repository.conflicts(businessId, startsAt, endsAt, exceptId);
        if (!conflicts.isEmpty()) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.APPOINTMENT_OVERLAP, "The time overlaps another appointment",
                    Map.of("conflicts", conflicts.stream().map(c -> Map.of("id", c.id().toString(),
                            "startsAt", c.startsAt().toString(), "endsAt", c.endsAt().toString())).toList()));
        }
    }

    private static ApiException notFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Appointment not found");
    }

    private static ApiException clientNotFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.CLIENT_NOT_FOUND, "Client not found");
    }

    private static ApiException serviceNotFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.SERVICE_NOT_FOUND, "Service not found");
    }
}
