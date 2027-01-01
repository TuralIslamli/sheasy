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

async function openForm() {
  renderWithIntl(<BookingFlow master={master} />);
  await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
  await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
  await screen.findByText('Məlumatlarınız');
}

async function fillAndSubmit(phone = '501234567', name = 'Leyla') {
  await userEvent.type(screen.getByLabelText('Adınız'), name);
  await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), phone);
  await userEvent.click(screen.getByRole('checkbox'));
  await userEvent.click(
    screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
  );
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

  it('advances to the form after picking a slot', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));

    const slot = await screen.findByRole('option', { name: '12:00' });
    await userEvent.click(slot);

    await waitFor(() =>
      expect(screen.getByText('Məlumatlarınız')).toBeInTheDocument(),
    );
  });

  it('on SLOT_UNAVAILABLE shows the toast and returns to the time step', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(
      new ApiError(409, 'SLOT_UNAVAILABLE'),
    );
    renderWithIntl(<BookingFlow master={master} />);

    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await screen.findByText('Məlumatlarınız');

    await fillAndSubmit();

    await waitFor(() =>
      expect(
        screen.getByText('Bu vaxt artıq tutulub. Başqa vaxt seçin'),
      ).toBeInTheDocument(),
    );
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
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
    await screen.findByText('Məlumatlarınız');
    await fillAndSubmit();

    await waitFor(() =>
      expect(
        screen.getByText('Qeydiyyatınız təsdiqləndi'),
      ).toBeInTheDocument(),
    );
    // Master phone shown as a tel: link; no cancel/reschedule control.
    const call = screen.getByRole('link', { name: /Zəng et/ });
    expect(call).toHaveAttribute('href', 'tel:+994501234567');
  });

  it('sends +994500000001 when the client types the country code', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockReturnValue(new Promise(() => {}));
    await openForm();
    await fillAndSubmit('+994 50 000 00 01');

    expect(createBooking).toHaveBeenCalledTimes(1);
    expect(createBooking.mock.calls[0][1]).toMatchObject({
      clientName: 'Leyla',
      clientPhone: '+994500000001',
    });
  });

  it('on BOOKING_UNAVAILABLE shows the unavailable text, no retry', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(new ApiError(409, 'BOOKING_UNAVAILABLE'));
    await openForm();
    await fillAndSubmit();

    expect(
      await screen.findByText('Usta hazırda online qeyd qəbul etmir'),
    ).toBeInTheDocument();
    expect(
      screen.queryByText('Xəta baş verdi. Yenidən cəhd edin'),
    ).not.toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: 'Yenidən cəhd et' }),
    ).not.toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
    ).toBeDisabled();
  });

  // PO 22.12: the link/@/phone text only when the name shows one; other
  // `format` reasons (here U+200B) keep the general text.
  it.each([
    ['format', 'Leyla https://salon.az', 'Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır'],
    ['format', 'leyla@salon', 'Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır'],
    ['format', 'Leyla 0501234567', 'Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır'],
    ['format', 'Leyla 050 123 45 67', 'Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır'],
    ['format', 'Ley\u200Bla', 'Adınızı düzgün daxil edin'],
    ['too_short', 'Leyla', 'Adınızı düzgün daxil edin'],
  ])('on VALIDATION_ERROR clientName %s for «%s» shows «%s» at the name field', async (code, name, text) => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(
      new ApiError(400, 'VALIDATION_ERROR', 'Request is invalid', {
        fields: [{ field: 'clientName', code }],
      }),
    );
    await openForm();
    await fillAndSubmit(undefined, name);

    expect(await screen.findByText(text)).toBeInTheDocument();
    expect(screen.getByLabelText('Adınız')).toHaveAttribute(
      'aria-invalid',
      'true',
    );
    expect(
      screen.queryByText('Xəta baş verdi. Yenidən cəhd edin'),
    ).not.toBeInTheDocument();

    // Editing the name clears the server error and re-enables the CTA.
    await userEvent.type(screen.getByLabelText('Adınız'), 'a');
    expect(screen.queryByText(text)).not.toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
    ).toBeEnabled();
  });

  it('drops the server name error after going back a step and reopening the form', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(
      new ApiError(400, 'VALIDATION_ERROR', 'Request is invalid', {
        fields: [{ field: 'clientName', code: 'too_short' }],
      }),
    );
    await openForm();
    await fillAndSubmit();
    await screen.findByText('Adınızı düzgün daxil edin');

    window.history.back();
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await screen.findByText('Məlumatlarınız');

    expect(
      screen.queryByText('Adınızı düzgün daxil edin'),
    ).not.toBeInTheDocument();
    expect(screen.getByLabelText('Adınız')).toHaveAttribute(
      'aria-invalid',
      'false',
    );
  });

  it('on VALIDATION_ERROR without known fields shows a check-details text', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(new ApiError(400, 'VALIDATION_ERROR'));
    await openForm();
    await fillAndSubmit();

    expect(
      await screen.findByText('Məlumatları yoxlayın və yenidən göndərin'),
    ).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: 'Yenidən cəhd et' }),
    ).not.toBeInTheDocument();
  });

  describe('server field errors, QA delta (PO 22.12)', () => {
    const FORMAT = 'Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır';
    const PHONE = 'Mobil nömrəni düzgün daxil edin';
    const CTA = 'Qeydiyyatı təsdiqlə';
    const invalid = (...fields: { field: string; code: string }[]) =>
      new ApiError(400, 'VALIDATION_ERROR', 'Request is invalid', { fields });
    const nameFormat = { field: 'clientName', code: 'format' };

    beforeEach(() => fetchSlots.mockImplementation(slotsImpl));

    it('shows name and phone errors together; fixing one keeps the other', async () => {
      createBooking.mockRejectedValue(
        invalid(nameFormat, { field: 'clientPhone', code: 'pattern' }),
      );
      await openForm();
      await fillAndSubmit(undefined, 'WWW.salon');

      expect(await screen.findByText(FORMAT)).toBeInTheDocument();
      expect(screen.getByText(PHONE)).toBeInTheDocument();

      await userEvent.type(screen.getByLabelText('Adınız'), 'a');
      expect(screen.queryByText(FORMAT)).not.toBeInTheDocument();
      expect(screen.getByText(PHONE)).toBeInTheDocument();
      expect(screen.getByRole('button', { name: CTA })).toBeDisabled();
    });

    it('resubmits the corrected name once, with a new Idempotency-Key', async () => {
      createBooking.mockRejectedValueOnce(invalid(nameFormat));
      createBooking.mockReturnValue(new Promise(() => {}));
      await openForm();
      await fillAndSubmit(undefined, 'leyla@salon');
      await screen.findByText(FORMAT);

      await userEvent.clear(screen.getByLabelText('Adınız'));
      await userEvent.type(screen.getByLabelText('Adınız'), 'Leyla');
      await userEvent.dblClick(screen.getByRole('button', { name: CTA }));

      expect(createBooking).toHaveBeenCalledTimes(2);
      const [first, second] = createBooking.mock.calls;
      expect(second[1]).toMatchObject({ clientName: 'Leyla' });
      expect(second[2]).not.toBe(first[2]);
    });

    it('browser Back and Forward reopen the form without the old error', async () => {
      createBooking.mockRejectedValue(invalid(nameFormat));
      await openForm();
      await fillAndSubmit(undefined, 'leyla@salon');
      await screen.findByText(FORMAT);

      window.history.back();
      await screen.findByText('Vaxt seçin');
      window.history.forward();
      await screen.findByText('Məlumatlarınız');

      expect(screen.queryByText(FORMAT)).not.toBeInTheDocument();
      expect(screen.getByLabelText('Adınız')).toHaveAttribute(
        'aria-invalid',
        'false',
      );
    });
  });
});
