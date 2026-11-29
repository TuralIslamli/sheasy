package app.sheasy.schedule;

import app.sheasy.event.DomainEventPublisher;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** {@code GET/PUT /v1/me/working-hours} (PROFILE-03). Existing appointments are never touched (D-43). */
@Service
public class WorkingHoursService {

    private final WorkingHoursRepository repository;
    private final DomainEventPublisher events;
    private final Clock clock;

    WorkingHoursService(WorkingHoursRepository repository, DomainEventPublisher events, Clock clock) {
        this.repository = repository;
        this.events = events;
        this.clock = clock;
    }

    /** Working weekdays only, sorted by weekday; the API layer adds the non-working ones. */
    @Transactional(readOnly = true)
    public List<DaySchedule> week(UUID businessId) {
        return repository.findWeek(businessId);
    }

    /**
     * Replaces the whole week atomically under the per-business lock. {@code days} are already validated and sorted
     * ({@link WorkingHoursValidator}); weekdays that are absent become non-working.
     */
    @Transactional
    public void replace(UUID businessId, UUID actorUserId, List<DaySchedule> days) {
        repository.lockBusiness(businessId);
        repository.replaceWeek(businessId, days, OffsetDateTime.ofInstant(clock.instant(), ZoneOffset.UTC));
        int breaks = days.stream().mapToInt(day -> day.breaks().size()).sum();
        events.publish(businessId, actorUserId, "working_hours.updated", null,
                Map.of("workingDays", days.size(), "breaks", breaks));
    }
}
