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
  expect(screen.getByText(serviceName).parentElement).toHaveClass('min-w-0', 'break-words');
});
