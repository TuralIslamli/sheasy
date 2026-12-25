package app.sheasy.booking;

import app.sheasy.appointments.AppointmentService;
import app.sheasy.common.error.ApiException;
import app.sheasy.common.error.ErrorCode;
import app.sheasy.config.TimeConfig;
import app.sheasy.event.DomainEventPublisher;
import app.sheasy.profile.ProfileService;
import app.sheasy.profile.PublicProfile;
import app.sheasy.services.ServiceCatalogService;
import app.sheasy.services.ServiceView;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

/**
 * The transaction of BOOKING-02 (flow step 2). Everything runs after the per-business lock, so readiness, the service,
 * the slot (days off and appointments included, PROFILE-05 F-3, BOOKING-01 F-5) and the DB limits see every committed
 * change and parallel bookings, manual appointments and days off are serialized. READ COMMITTED: each statement after
 * the lock sees what committed before it ({@code ClientResolver} relies on it too).
 */
@Service
class OnlineBookingWriter {

    private static final DateTimeFormatter HH_MM = DateTimeFormatter.ofPattern("HH:mm");

    private final AppointmentService appointments;
    private final ProfileService profiles;
    private final ServiceCatalogService services;
    private final SlotEngine engine;
    private final OnlineBookingRepository repository;
    private final DomainEventPublisher events;
    private final BookingLimits limits;
    private final String privacyPolicyVersion;

    OnlineBookingWriter(AppointmentService appointments, ProfileService profiles, ServiceCatalogService services, SlotEngine engine,
                        OnlineBookingRepository repository, DomainEventPublisher events, BookingLimits limits,
                        @Value("${sheasy.legal.privacy-policy-version}") String privacyPolicyVersion) {
        this.appointments = appointments;
        this.profiles = profiles;
        this.services = services;
        this.engine = engine;
        this.repository = repository;
        this.events = events;
        this.limits = limits;
        this.privacyPolicyVersion = privacyPolicyVersion;
    }

    /**
     * @throws ApiException {@code 409 BOOKING_UNAVAILABLE}, {@code 404 SERVICE_NOT_FOUND}, {@code 409 SLOT_UNAVAILABLE}
     * @throws BookingLimitReached L1, L2, L3, L5, L7, future (TECH-44)
     */
    @Transactional(isolation = Isolation.READ_COMMITTED)
    public PublicBookingConfirmation create(UUID businessId, NewBooking booking, String phoneHash, String ipHash,
                                            String deviceHash, Instant now) {
        appointments.lockBusiness(businessId);
        PublicProfile profile = profiles.publicProfile(businessId);
        if (!profile.bookingAvailable()) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.BOOKING_UNAVAILABLE, "Online booking is unavailable");
        }
        ServiceView service = services.find(businessId, booking.serviceId()).filter(ServiceView::isPublic)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, ErrorCode.SERVICE_NOT_FOUND, "Service not found"));
        LocalDate date = LocalDate.ofInstant(booking.startsAt(), TimeConfig.BUSINESS_ZONE);
        List<Instant> free = engine.freeSlots(businessId, service.durationMinutes(), profile.bufferMinutes(), date, date, now).get(date);
        if (!free.contains(booking.startsAt())) {
            throw new ApiException(HttpStatus.CONFLICT, ErrorCode.SLOT_UNAVAILABLE, "The time is not available");
        }
        OnlineBookingRepository.Counts counts = repository.counts(businessId, phoneHash, deviceHash, ipHash, now);
        String limit = counts.l1() >= limits.l1PhoneMasterFuture ? "L1" : counts.l2() >= limits.l2PhoneDaily ? "L2"
                : counts.l3() >= limits.l3DeviceDaily ? "L3" : counts.l5() >= limits.l5MasterDaily ? "L5"
                : counts.l7() >= limits.l7IpMasterDaily ? "L7"
                : appointments.futureLimitReached(businessId, now) ? "future" : null;
        if (limit != null) {
            throw new BookingLimitReached(limit);
        }
        UUID id = appointments.createOnline(businessId, service, booking.clientName(), booking.clientPhone(), booking.startsAt(), now);
        repository.insert(id, businessId, phoneHash, ipHash, deviceHash, booking.locale().name(), privacyPolicyVersion, now);
        // No client data in the properties (D-59).
        events.publish(businessId, null, "booking.created", id, Map.of("source", "online",
                "durationMinutes", service.durationMinutes(), "leadTimeMinutes", Duration.between(now, booking.startsAt()).toMinutes()));
        Instant endsAt = booking.startsAt().plus(Duration.ofMinutes(service.durationMinutes()));
        return new PublicBookingConfirmation(id, "confirmed",
                new PublicBookingConfirmation.Master(profile.displayName(), profile.contactPhone(), profile.address()),
                service.name(),
                service.durationMinutes(), service.priceAmount().toPlainString(), "AZN", booking.startsAt(), endsAt, date,
                HH_MM.format(booking.startsAt().atZone(TimeConfig.BUSINESS_ZONE)), booking.clientName());
    }
}
