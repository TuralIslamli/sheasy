package app.sheasy.schedule;

import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.config.TimeConfig;
import app.sheasy.event.DomainEventPublisher;
import java.time.Clock;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Days off of the master (PROFILE-05 rules 1–10). Every write takes the per-business lock first (rule 9), so the overlap
 * and limit checks see every committed range and an online booking sees either the old or the new set. Special days of the
 * saved range are deleted (FB-10 rule 11). Appointments are never touched (D-43).
 */
@Service
public class DayOffService {

    static final int LIMIT = 100;
    private static final int MAX_DAYS = 365;

    private final DayOffRepository repository;
    private final SpecialDayRepository specialDays;
    private final DomainEventPublisher events;
    private final Clock clock;

    DayOffService(DayOffRepository repository, SpecialDayRepository specialDays, DomainEventPublisher events, Clock clock) {
        this.repository = repository;
        this.specialDays = specialDays;
        this.events = events;
        this.clock = clock;
    }

    /** Rule 7: ranges with {@code endDate ≥ today}, sorted by {@code startDate}. */
    @Transactional(readOnly = true)
    public List<DayOffView> list(UUID businessId) {
        return repository.listCurrent(businessId, today());
    }

    /** @throws ApiException {@code 400 DAY_OFF_INVALID}, {@code 409 DAY_OFF_OVERLAP}, {@code 422 DAY_OFF_LIMIT} */
    @Transactional
    public DayOffView create(UUID businessId, UUID actorUserId, DayOffChanges input) {
        LocalDate today = today();
        checkRange(input.startDate(), input.endDate(), today, true);
        repository.lockBusiness(businessId);
        checkOverlap(businessId, input.startDate(), input.endDate(), null);
        if (repository.countCurrent(businessId, today) >= LIMIT) {
            throw new ApiException(HttpStatus.UNPROCESSABLE_CONTENT, ErrorCode.DAY_OFF_LIMIT, "Too many days off");
        }
        UUID id = UUID.randomUUID();
        repository.insert(businessId, id, input.startDate(), input.endDate(), input.label(), clock.instant());
        specialDays.delete(businessId, input.startDate(), input.endDate());
        // No label in the properties (D-59).
        int days = (int) ChronoUnit.DAYS.between(input.startDate(), input.endDate()) + 1;
        events.publish(businessId, actorUserId, "day_off.created", id, Map.of("days", days));
        return repository.find(businessId, id).orElseThrow();
    }

    /**
     * Rule 6: a {@code startDate} already in the past may stay as it is (ongoing range).
     *
     * @throws ApiException {@code 404 NOT_FOUND}, {@code 400 DAY_OFF_INVALID}, {@code 409 DAY_OFF_OVERLAP}
     */
    @Transactional
    public DayOffView update(UUID businessId, UUID id, DayOffChanges changes) {
        LocalDate today = today();
        repository.lockBusiness(businessId);
        DayOffView current = findCurrent(businessId, id, today);
        LocalDate start = changes.startDate() == null ? current.startDate() : changes.startDate();
        LocalDate end = changes.endDate() == null ? current.endDate() : changes.endDate();
        checkRange(start, end, today, !start.equals(current.startDate()));
        checkOverlap(businessId, start, end, id);
        repository.update(businessId, id, start, end, changes.setLabel() ? changes.label() : current.label(), clock.instant());
        specialDays.delete(businessId, start, end);
        return repository.find(businessId, id).orElseThrow();
    }

    /** Rule 8. @throws ApiException {@code 404 NOT_FOUND} */
    @Transactional
    public void delete(UUID businessId, UUID id) {
        LocalDate today = today();
        repository.lockBusiness(businessId);
        findCurrent(businessId, id, today);
        repository.delete(businessId, id);
    }

    /** Rule 7: an ended range ({@code endDate < today}) is not found, like an unknown id or another master's id. */
    private DayOffView findCurrent(UUID businessId, UUID id, LocalDate today) {
        return repository.find(businessId, id).filter(dayOff -> !dayOff.endDate().isBefore(today))
                .orElseThrow(DayOffService::notFound);
    }

    /** Rule 2, checked in this order. */
    private static void checkRange(LocalDate start, LocalDate end, LocalDate today, boolean startMustBeFuture) {
        if (startMustBeFuture && start.isBefore(today)) {
            throw invalid("start_in_past");
        }
        if (end.isBefore(start)) {
            throw invalid("end_before_start");
        }
        if (ChronoUnit.DAYS.between(start, end) > MAX_DAYS) {
            throw invalid("too_long");
        }
        if (end.isAfter(today.plusDays(MAX_DAYS))) {
            throw invalid("beyond_horizon");
        }
    }

    /** Rule 4: adjacent ranges are allowed, a shared date is not. */
    private void checkOverlap(UUID businessId, LocalDate start, LocalDate end, UUID exceptId) {
        repository.overlapping(businessId, start, end, exceptId).ifPresent(other -> {
            throw overlap(other);
        });
    }

    static ApiException overlap(UUID conflictingDayOffId) {
        return new ApiException(HttpStatus.CONFLICT, ErrorCode.DAY_OFF_OVERLAP, "The dates overlap another day off",
                Map.of("conflictingDayOffId", conflictingDayOffId.toString()));
    }

    private LocalDate today() {
        return LocalDate.ofInstant(clock.instant(), TimeConfig.BUSINESS_ZONE);
    }

    private static ApiException invalid(String reason) {
        return new ApiException(HttpStatus.BAD_REQUEST, ErrorCode.DAY_OFF_INVALID, "Day off dates are invalid",
                Map.of("reason", reason));
    }

    private static ApiException notFound() {
        return new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Day off not found");
    }
}
