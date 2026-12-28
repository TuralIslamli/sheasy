package app.sheasy.devices;

import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import java.time.Clock;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Push registrations of a user (NOTIFY-01). AUTH-01 logout calls {@link #delete}. */
@Service
public class DeviceService {

    private static final Logger log = LoggerFactory.getLogger(DeviceService.class);

    /** Prometheus: {@code device_reassigned_total}. No labels. */
    static final String REASSIGNED = "device.reassigned";

    private final DeviceRepository repository;
    private final Clock clock;
    private final MeterRegistry metrics;

    DeviceService(DeviceRepository repository, Clock clock, ObjectProvider<MeterRegistry> metrics) {
        this.repository = repository;
        this.clock = clock;
        this.metrics = metrics.getIfAvailable(SimpleMeterRegistry::new);
    }

    /** Rules 2 and 3 in one transaction. */
    @Transactional
    public DeviceView register(UUID userId, NewDevice device) {
        repository.lockUser(userId);
        DeviceRepository.Upserted upserted = repository.upsert(userId, device, clock.instant());
        DeviceView view = upserted.view();
        if (upserted.previousUserId() != null && !upserted.previousUserId().equals(userId)) {
            metrics.counter(REASSIGNED).increment();
            log.info("device_reassigned"); // no token, no user ids (F-2)
        }
        repository.trimToLimit(userId, view.id());
        return view;
    }

    /** For tests: the registry may be the in-memory fallback when no exporter is configured. */
    MeterRegistry metrics() {
        return metrics;
    }

    /** Every device of the user: refresh-token reuse, and later logout-all (AUTH-04) and account deletion. */
    public int deleteAll(UUID userId) {
        return repository.deleteAll(userId);
    }

    /** AUTH-03 rule 12: every device of the user except {@code keepDeviceId}; an unknown or foreign id keeps nothing. */
    public int deleteAllExcept(UUID userId, UUID keepDeviceId) {
        return keepDeviceId == null ? repository.deleteAll(userId) : repository.deleteAllExcept(userId, keepDeviceId);
    }

    /** NOTIFY-02: recipients of a push about the business, with tokens (internal; {@link DeviceView} has no token). */
    public List<PushTarget> pushTargets(UUID businessId) {
        return repository.pushTargets(businessId, clock.instant().minus(DeviceRetention.KEEP));
    }

    /** NOTIFY-02 rule 8: FCM answered {@code UNREGISTERED} / {@code INVALID_ARGUMENT} for this device's token. */
    public void deleteInvalid(UUID deviceId) {
        repository.deleteById(deviceId);
    }

    /** Rule 4: someone else's or an unknown id changes nothing. */
    public void delete(UUID userId, UUID deviceId) {
        repository.delete(userId, deviceId);
    }
}
