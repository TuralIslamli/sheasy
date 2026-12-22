package app.sheasy.schedule;

import app.sheasy.appointments.FieldErrors;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.config.TimeConfig;
import app.sheasy.event.DomainEventPublisher;
import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Special hours of one date (FB-10). A date never has a day off and a special day at the same time; every write takes the
 * per-business lock first (rule 12). Appointments are never touched (D-43).
 */
@Service
public class SpecialDayService {

    private static final int MAX_DAYS = 365;

    private final SpecialDayRepository repository;
    private final DayOffRepository daysOff;
    private final DomainEventPublisher events;
    private final Clock clock;

    SpecialDayService(SpecialDayRepository repository, DayOffRepository daysOff, DomainEventPublisher events, Clock clock) {
        this.repository = repository;
        this.daysOff = daysOff;
        this.events = events;
        this.clock = clock;
    }

    /** Current and future special days sorted by date; past ones are kept but not returned (rule 3). */
    @Transactional(readOnly = true)
    public List<SpecialDayView> list(UUID businessId) {
        LocalDate today = today();
        return repository.list(businessId, today, today.plusDays(MAX_DAYS));
    }

    /** Rule 1. @throws ApiException {@code 400 VALIDATION_ERROR} {@code date: min | max} */
    public void checkDate(LocalDate date) {
        LocalDate today = today();
        if (date.isBefore(today)) {
            throw FieldErrors.invalid("date", "min");
        }
        if (date.isAfter(today.plusDays(MAX_DAYS))) {
            throw FieldErrors.invalid("date", "max");
        }
    }

    /**
     * Creates or replaces the special day. A single-date day off on {@code date} is deleted (rule 9). {@code date} passed
     * {@link #checkDate}, {@code hours} the shared validator of the working hours.
     *
     * @throws ApiException {@code 409 DAY_OFF_OVERLAP}: a longer day off covers {@code date} (rule 10)
     */
    @Transactional
    public SpecialDayView put(UUID businessId, UUID actorUserId, LocalDate date, DaySchedule hours) {
        daysOff.lockBusiness(businessId);
        daysOff.overlapping(businessId, date, date, null).flatMap(id -> daysOff.find(businessId, id)).ifPresent(dayOff -> {
            if (!dayOff.startDate().equals(dayOff.endDate())) {
                throw DayOffService.overlap(dayOff.id());
            }
            daysOff.delete(businessId, dayOff.id());
        });
        repository.replace(businessId, date, hours, clock.instant());
        events.publish(businessId, actorUserId, "special_day.saved", null, Map.of("breaks", hours.breaks().size()));
        return repository.list(businessId, date, date).getFirst();
    }

    /** Rule 13. @throws ApiException {@code 404 NOT_FOUND}: no special day on this date, or the date is past */
    @Transactional
    public void delete(UUID businessId, LocalDate date) {
        daysOff.lockBusiness(businessId);
        if (date.isBefore(today()) || repository.delete(businessId, date, date) == 0) {
            throw new ApiException(HttpStatus.NOT_FOUND, ErrorCode.NOT_FOUND, "Special day not found");
        }
    }

    private LocalDate today() {
        return LocalDate.ofInstant(clock.instant(), TimeConfig.BUSINESS_ZONE);
    }
}
