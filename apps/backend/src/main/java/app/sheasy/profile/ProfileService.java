package app.sheasy.profile;

import app.sheasy.auth.AppLocale;
import app.sheasy.event.DomainEventPublisher;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code GET /v1/me}, {@code PATCH /v1/me}, {@code PATCH /v1/me/profile} (PROFILE-01). The profile is the caller's
 * business (D-59); {@code businessId} comes from {@code BusinessContext}, never from the request. Days off do not affect
 * readiness (D-43).
 */
@Service
public class ProfileService {

    private final ProfileRepository repository;
    private final DomainEventPublisher events;
    private final SlugAutoRegeneration slugs;
    private final Clock clock;

    ProfileService(ProfileRepository repository, DomainEventPublisher events, SlugAutoRegeneration slugs, Clock clock) {
        this.repository = repository;
        this.events = events;
        this.slugs = slugs;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public MeView me(UUID userId, UUID businessId) {
        return view(userId, businessId);
    }

    @Transactional
    public MeView updateLocale(UUID userId, UUID businessId, AppLocale locale) {
        repository.updateLocale(userId, locale, clock.instant());
        return view(userId, businessId);
    }

    /**
     * Applies the changes under the per-business lock. The first {@code onboardingCompleted=true} sets
     * {@code onboarding_completed_at} and writes {@code onboarding.completed} in the same transaction; later calls keep
     * the first timestamp and write nothing (rule 4, 12). Setting a non-empty {@code displayName} calls
     * {@link SlugAutoRegeneration} in the same transaction (rule 7).
     */
    @Transactional
    public MeView updateProfile(UUID userId, UUID businessId, ProfileChanges changes) {
        MeView.Business current = repository.lockBusiness(businessId);
        Instant now = clock.instant();
        String displayName = changes.setDisplayName() ? changes.displayName() : current.displayName();
        String contactPhone = changes.setContactPhone() ? changes.contactPhone() : current.contactPhone();
        String address = changes.setAddress() ? changes.address() : current.address();
        String addressVisibility = changes.addressVisibility() != null ? changes.addressVisibility() : current.addressVisibility();
        List<Sector> sectors = changes.sectors() != null ? changes.sectors() : current.sectors();
        boolean bookingEnabled = changes.bookingEnabled() != null ? changes.bookingEnabled() : current.bookingEnabled();
        int bufferMinutes = changes.bufferMinutes() != null ? changes.bufferMinutes() : current.bufferMinutes();
        boolean firstCompletion = changes.completeOnboarding() && current.onboardingCompletedAt() == null;
        Instant completedAt = firstCompletion ? now : current.onboardingCompletedAt();

        repository.updateBusiness(businessId, displayName, contactPhone, address, addressVisibility, sectors, bookingEnabled,
                bufferMinutes, completedAt, now);
        if (changes.setDisplayName() && displayName != null) {
            slugs.regenerateFromName(businessId, displayName);
        }
        if (firstCompletion) {
            events.publish(businessId, userId, "onboarding.completed", null, Map.of());
        }
        return view(userId, businessId);
    }

    /** BOOKING-01: the public master data; {@code bookingAvailable} = the same readiness as {@code GET /v1/me}. */
    @Transactional(readOnly = true)
    public PublicProfile publicProfile(UUID businessId) {
        MeView.Business business = repository.findBusiness(businessId);
        return new PublicProfile(business.slug(), business.displayName(), business.sectors(), business.bufferMinutes(),
                missing(businessId, business).isEmpty(), business.contactPhone(), business.address(),
                "public".equals(business.addressVisibility()));
    }

    private MeView view(UUID userId, UUID businessId) {
        MeView.Account account = repository.findAccount(userId);
        MeView.Business business = repository.findBusiness(businessId);
        return new MeView(account, repository.findSignInMethods(userId), business, missing(businessId, business),
                repository.countOnlineBookings(businessId));
    }

    /** Fixed order: display_name, contact_phone, services, working_hours, booking_disabled (rule 8). */
    private List<MissingReadiness> missing(UUID businessId, MeView.Business business) {
        List<MissingReadiness> missing = new ArrayList<>();
        if (business.displayName() == null) {
            missing.add(MissingReadiness.display_name);
        }
        if (business.contactPhone() == null) {
            missing.add(MissingReadiness.contact_phone);
        }
        if (!repository.hasActiveService(businessId)) {
            missing.add(MissingReadiness.services);
        }
        if (!repository.hasWorkingDay(businessId)) {
            missing.add(MissingReadiness.working_hours);
        }
        if (!business.bookingEnabled()) {
            missing.add(MissingReadiness.booking_disabled);
        }
        return missing;
    }
}
