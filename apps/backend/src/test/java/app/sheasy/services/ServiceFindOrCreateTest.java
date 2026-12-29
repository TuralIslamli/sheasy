package app.sheasy.services;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import app.sheasy.event.DomainEventPublisher;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** FB-05 rule 7 (AC13a): at most 2 attempts of insert → select in {@code findOrCreateForAppointment}. */
class ServiceFindOrCreateTest {

    private static final UUID BUSINESS = UUID.randomUUID();
    private static final UUID ACTOR = UUID.randomUUID();

    private final ServiceRepository repository = mock(ServiceRepository.class);
    private final DomainEventPublisher events = mock(DomainEventPublisher.class);
    private final ServiceCatalogService service = new ServiceCatalogService(repository, events,
            Clock.fixed(Instant.parse("2026-12-18T10:00:00Z"), ZoneOffset.UTC));

    private UUID call() {
        return service.findOrCreateForAppointment(BUSINESS, ACTOR, "Yeni", 60, new BigDecimal("10"));
    }

    @Test
    void conflictingRowVanishingTwiceFailsAfterExactlyTwoAttempts() {
        when(repository.insertIfAbsent(eq(BUSINESS), any(), anyString(), anyInt(), any(), any())).thenReturn(false);
        when(repository.findIdByName(BUSINESS, "Yeni")).thenReturn(Optional.empty());

        assertThatThrownBy(this::call).isInstanceOf(IllegalStateException.class);

        verify(repository, times(2)).insertIfAbsent(eq(BUSINESS), any(), anyString(), anyInt(), any(), any());
        verify(repository, times(2)).findIdByName(BUSINESS, "Yeni");
        verify(events, never()).publish(any(), any(), anyString(), any(), anyMap());
    }

    @Test
    void secondAttemptInsertsAndPublishesOneEvent() {
        when(repository.insertIfAbsent(eq(BUSINESS), any(), anyString(), anyInt(), any(), any())).thenReturn(false, true);
        when(repository.findIdByName(BUSINESS, "Yeni")).thenReturn(Optional.empty());

        UUID id = call();

        assertThat(id).isNotNull();
        verify(repository, times(1)).findIdByName(BUSINESS, "Yeni");
        verify(events).publish(eq(BUSINESS), eq(ACTOR), eq("service.created"), eq(id), anyMap());
    }

    @Test
    void anExistingServiceIsReturnedAfterOneAttempt() {
        UUID existing = UUID.randomUUID();
        when(repository.insertIfAbsent(eq(BUSINESS), any(), anyString(), anyInt(), any(), any())).thenReturn(false);
        when(repository.findIdByName(BUSINESS, "Yeni")).thenReturn(Optional.of(existing));

        assertThat(call()).isEqualTo(existing);
        verify(repository, times(1)).insertIfAbsent(eq(BUSINESS), any(), anyString(), anyInt(), any(), any());
    }
}
