package app.sheasy.devices;

import java.time.Clock;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Push registrations of a user (NOTIFY-01). AUTH-01 logout calls {@link #delete}. */
@Service
public class DeviceService {

    private final DeviceRepository repository;
    private final Clock clock;

    DeviceService(DeviceRepository repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }

    /** Rules 2 and 3 in one transaction. */
    @Transactional
    public DeviceView register(UUID userId, NewDevice device) {
        repository.lockUser(userId);
        DeviceView view = repository.upsert(userId, device, clock.instant());
        repository.trimToLimit(userId, view.id());
        return view;
    }

    /** Rule 4: someone else's or an unknown id changes nothing. */
    public void delete(UUID userId, UUID deviceId) {
        repository.delete(userId, deviceId);
    }
}
