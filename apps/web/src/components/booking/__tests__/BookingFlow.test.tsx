import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { renderWithIntl } from '@/test-utils/render';
import { BookingFlow } from '../BookingFlow';
import { ApiError } from '@/lib/api-client';
import type { PublicMaster } from '@/lib/types';

jest.mock('next/navigation', () => ({
  usePathname: () => '/az/aynur-nails',
  useParams: () => ({ locale: 'az' }),
  useRouter: () => ({ replace: jest.fn(), push: jest.fn() }),
}));

const fetchSlots = jest.fn();
const createBooking = jest.fn();
jest.mock('@/lib/api-client', () => {
  const actual = jest.requireActual('@/lib/api-client');
  return {
    ...actual,
    fetchSlots: (...args: unknown[]) => fetchSlots(...args),
    createBooking: (...args: unknown[]) => createBooking(...args),
  };
});

const master: PublicMaster = {
  slug: 'aynur-nails',
  displayName: 'Aynur Məmmədova',
  sectors: ['manicure'],
  timezone: 'Asia/Baku',
  bookingAvailable: true,
  captchaRequired: false,
  services: [
    {
      id: 's1',
      name: 'Manikür',
      durationMinutes: 45,
      priceAmount: '30.00',
      currency: 'AZN',
    },
  ],
};

// Echo the requested `from` date as the day that has slots, so the day lands
// inside the real-today horizon the component builds.
function slotsImpl(
  _slug: string,
  _serviceId: string,
  from: string,
  to: string,
) {
  return Promise.resolve({
    serviceId: 's1',
    timezone: 'Asia/Baku' as const,
    horizonEndDate: to,
    days: [
      {
        date: from,
        slots: [
          { startsAt: '2026-12-01T08:00:00Z', localTime: '12:00' },
          { startsAt: '2026-12-01T08:15:00Z', localTime: '12:15' },
        ],
      },
    ],
  });
}

describe('BookingFlow', () => {
  beforeEach(() => {
    fetchSlots.mockReset();
    createBooking.mockReset();
    window.history.pushState({}, '', '/az/aynur-nails');
  });

  it('advances from service to time step on service tap', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={master} />);

    expect(screen.getByText('Xidmət seçin')).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));

    await waitFor(() =>
      expect(screen.getByText('Vaxt seçin')).toBeInTheDocument(),
    );
    expect(fetchSlots).toHaveBeenCalled();
  });

  it('tapping a slot highlights it; «Davam et» advances to the form', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));

    const cta = screen.getByRole('button', { name: 'Davam et' });
    expect(cta).toBeDisabled();
    expect(screen.getByText('Yuxarıdan uyğun vaxtı seçin')).toBeInTheDocument();

    const slot = await screen.findByRole('option', { name: '12:00' });
    // Grouped by part of day; empty groups are hidden.
    expect(screen.getByRole('listbox', { name: 'Gündüz' })).toBeInTheDocument();
    expect(screen.queryByRole('listbox', { name: 'Səhər' })).not.toBeInTheDocument();
    await userEvent.click(slot);

    // Still on step 2: slot highlighted, CTA enabled, hint gone.
    expect(slot).toHaveAttribute('aria-selected', 'true');
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
    expect(screen.queryByText('Yuxarıdan uyğun vaxtı seçin')).not.toBeInTheDocument();
    expect(cta).toBeEnabled();

    await userEvent.click(cta);
    await waitFor(() =>
      expect(screen.getByText('Məlumatlarınız')).toBeInTheDocument(),
    );
    expect(screen.getByText('Addım 3 / 3')).toBeInTheDocument();
  });

  it('on SLOT_UNAVAILABLE shows the toast and returns to the time step', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(
      new ApiError(409, 'SLOT_UNAVAILABLE'),
    );
    renderWithIntl(<BookingFlow master={master} />);

    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');

    await userEvent.type(
      screen.getByLabelText('Telefon nömrəsi'),
      '501234567',
    );
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(
      screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
    );

    await waitFor(() =>
      expect(
        screen.getByText('Bu vaxt artıq tutulub. Başqa vaxt seçin'),
      ).toBeInTheDocument(),
    );
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
    // The taken slot is no longer selected.
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
  });

  it('shows the confirmation on 201', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockResolvedValue({
      bookingId: 'b1',
      status: 'confirmed',
      master: { displayName: 'Aynur Məmmədova', phoneNumber: '+994501234567' },
      serviceName: 'Manikür',
      durationMinutes: 45,
      priceAmount: '30.00',
      currency: 'AZN',
      startsAt: '2026-12-01T08:00:00Z',
      endsAt: '2026-12-01T08:45:00Z',
      localDate: '2026-12-01',
      localTime: '12:00',
      clientName: 'Leyla',
    });
    renderWithIntl(<BookingFlow master={master} />);

    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    await userEvent.type(
      screen.getByLabelText('Telefon nömrəsi'),
      '501234567',
    );
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(
      screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
    );

    await waitFor(() =>
      expect(
        screen.getByText('Qeydiyyatınız təsdiqləndi'),
      ).toBeInTheDocument(),
    );
    // Master phone shown as a tel: link; no cancel/reschedule control.
    const call = screen.getByRole('link', { name: /Zəng et/ });
    expect(call).toHaveAttribute('href', 'tel:+994501234567');
  });
});
