import { screen } from '@testing-library/react';
import { renderWithIntl } from '@/test-utils/render';
import { Confirmation } from '../Confirmation';

// ACC-W3. jsdom has no layout: the classes that wrap a 60-character word are
// checked here, the width itself in a browser at 360 px.
it('wraps a 60-character name and service without spaces', () => {
  const clientName = 'A'.repeat(60);
  const serviceName = 'B'.repeat(60);
  renderWithIntl(
    <Confirmation
      clientPhone="+994559998877"
      data={{
        bookingId: 'b1',
        status: 'confirmed',
        master: { displayName: 'Aynur', phoneNumber: '+994501234567' },
        serviceName,
        durationMinutes: 45,
        priceAmount: '30.00',
        currency: 'AZN',
        startsAt: '2026-12-01T08:00:00Z',
        endsAt: '2026-12-01T08:45:00Z',
        localDate: '2026-12-01',
        localTime: '12:00',
        clientName,
      }}
    />,
  );
  expect(screen.getByText(clientName).parentElement).toHaveClass('break-words');
  expect(screen.getByText(serviceName)).toHaveClass('[overflow-wrap:anywhere]');
});

it('shows the master phone in groups, the call link keeps the plain number (TECH-69)', () => {
  renderWithIntl(
    <Confirmation
      clientPhone="+994559998877"
      data={{
        bookingId: 'b1',
        status: 'confirmed',
        master: { displayName: 'Aynur', phoneNumber: '+994501234567' },
        serviceName: 'Manikür',
        durationMinutes: 45,
        priceAmount: '30.00',
        currency: 'AZN',
        startsAt: '2026-12-01T08:00:00Z',
        endsAt: '2026-12-01T08:45:00Z',
        localDate: '2026-12-01',
        localTime: '12:00',
        clientName: 'Leyla',
      }}
    />,
  );
  // With large text the number wraps, only after «+994» (TECH-142).
  const tail = screen.getByText('50 123-45-67');
  expect(tail).toHaveClass('whitespace-nowrap');
  expect(tail.parentElement).toHaveTextContent('+994 50 123-45-67');
  expect(screen.getByRole('link', { name: 'Zəng et' })).toHaveAttribute(
    'href',
    'tel:+994501234567',
  );
});

it('shows the number the client typed, as it was sent (TECH-136)', () => {
  renderWithIntl(
    <Confirmation
      clientPhone="+994559998877"
      data={{
        bookingId: 'b1',
        status: 'confirmed',
        master: { displayName: 'Aynur', phoneNumber: '+994501234567' },
        serviceName: 'Manikür',
        durationMinutes: 45,
        priceAmount: '30.00',
        currency: 'AZN',
        startsAt: '2026-12-01T08:00:00Z',
        endsAt: '2026-12-01T08:45:00Z',
        localDate: '2026-12-01',
        localTime: '12:00',
        clientName: 'Leyla',
      }}
    />,
  );
  expect(screen.getByText('Nömrəniz').nextSibling).toHaveTextContent('+994 55 999-88-77');
});
