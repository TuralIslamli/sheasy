import { act, render, screen, waitFor } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import userEvent from '@testing-library/user-event';
import { renderWithIntl } from '@/test-utils/render';
import { BookingFlow, drafts, resolveStep } from '../BookingFlow';
import { todayInBaku } from '../dates';
import { ApiError } from '@/lib/api-client';
import type { PublicMaster } from '@/lib/types';
import az from '../../../../messages/az.json';
import ru from '../../../../messages/ru.json';
import en from '../../../../messages/en.json';

// Mirrors the App Router: useSearchParams follows pushState/replaceState and
// back/forward (jsdom fires no event on push/replace, so we emit one).
jest.mock('next/navigation', () => {
  const { useSyncExternalStore } = require('react');
  const subscribe = (cb: () => void) => {
    window.addEventListener('popstate', cb);
    window.addEventListener('test:urlchange', cb);
    return () => {
      window.removeEventListener('popstate', cb);
      window.removeEventListener('test:urlchange', cb);
    };
  };
  return {
    usePathname: () => '/az/aynur-nails',
    useParams: () => ({ locale: 'az' }),
    useRouter: () => ({ replace: jest.fn(), push: jest.fn() }),
    useSearchParams: () =>
      new URLSearchParams(
        useSyncExternalStore(subscribe, () => window.location.search),
      ),
  };
});

for (const m of ['pushState', 'replaceState'] as const) {
  const orig = window.history[m].bind(window.history);
  window.history[m] = (...args: Parameters<History['pushState']>) => {
    orig(...args);
    window.dispatchEvent(new Event('test:urlchange'));
  };
}


const fetchSlots = jest.fn();
const createBooking = jest.fn();
const fetchMaster = jest.fn();
jest.mock('@/lib/api-client', () => {
  const actual = jest.requireActual('@/lib/api-client');
  return {
    ...actual,
    fetchSlots: (...args: unknown[]) => fetchSlots(...args),
    createBooking: (...args: unknown[]) => createBooking(...args),
    fetchMaster: (...args: unknown[]) => fetchMaster(...args),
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

describe('resolveStep', () => {
  it('caps the requested step by what is selected', () => {
    expect(resolveStep(null, false, false)).toBe(1);
    expect(resolveStep('3', false, false)).toBe(1);
    expect(resolveStep('3', true, false)).toBe(2);
    expect(resolveStep('3', true, true)).toBe(3);
    expect(resolveStep('2', true, true)).toBe(2);
    expect(resolveStep('abc', true, true)).toBe(1);
  });
});

async function openForm() {
  renderWithIntl(<BookingFlow master={master} />);
  await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
  await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
  await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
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
    fetchMaster.mockReset();
    drafts.clear();
    sessionStorage.clear();
    window.history.pushState({}, '', '/az/aynur-nails');
  });

  it('keeps service, slot and step across a remount (language switch, TECH-39)', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    const first = renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:15' }));

    // Step 2 with a highlighted slot survives a remount.
    first.unmount();
    const second = renderWithIntl(<BookingFlow master={master} />);
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
    expect(
      await screen.findByRole('option', { name: '12:15' }),
    ).toHaveAttribute('aria-selected', 'true');
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeEnabled();

    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');

    // Step 3 survives too; storage holds no form values.
    second.unmount();
    renderWithIntl(<BookingFlow master={master} />);
    expect(screen.getByText('Məlumatlarınız')).toBeInTheDocument();
    expect(screen.getAllByText(/12:15/).length).toBeGreaterThan(0);
    expect(sessionStorage.getItem('sheasy:booking:aynur-nails')).not.toMatch(
      /name|phone/i,
    );
  });

  it('ignores stale or corrupt saved progress and starts at step 1 (TECH-39)', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    window.history.replaceState(null, '', '/az/aynur-nails?step=3');
    const key = 'sheasy:booking:aynur-nails';
    for (const saved of [
      '{not json',
      '42',
      JSON.stringify({ serviceId: 'removed', slot: { startsAt: '2099-01-01T08:00:00Z', localTime: '12:00' }, slotDate: '2099-01-01' }),
    ]) {
      sessionStorage.setItem(key, saved);
      const r = renderWithIntl(<BookingFlow master={master} />);
      expect(screen.getByText('Xidmət seçin')).toBeInTheDocument();
      r.unmount();
    }

    // A slot on a past day is dropped; the service is kept (step 2, nothing picked).
    sessionStorage.setItem(
      key,
      JSON.stringify({ serviceId: 's1', slot: { startsAt: '2020-01-01T08:00:00Z', localTime: '12:00' }, slotDate: '2020-01-01' }),
    );
    renderWithIntl(<BookingFlow master={master} />);
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
    await screen.findByRole('option', { name: '12:00' });
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
  });

  it('drops a restored slot that is no longer free, keeps the service (TECH-39)', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    sessionStorage.setItem(
      'sheasy:booking:aynur-nails',
      JSON.stringify({
        serviceId: 's1',
        slot: { startsAt: '2026-12-01T05:00:00Z', localTime: '09:00' },
        slotDate: todayInBaku(),
      }),
    );
    window.history.pushState({}, '', '/az/aynur-nails?step=2');
    renderWithIntl(<BookingFlow master={master} />);

    await screen.findByRole('option', { name: '12:00' });
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
    expect(screen.queryByText(/09:00/)).not.toBeInTheDocument();
    expect(screen.getByText('Yuxarıdan uyğun vaxtı seçin')).toBeInTheDocument();
  });

  it('keeps progress per master: another slug starts clean', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    const first = renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await screen.findByRole('option', { name: '12:00' });
    first.unmount();

    // Same service id, different master: nothing carried over.
    renderWithIntl(<BookingFlow master={{ ...master, slug: 'other-master' }} />);
    expect(screen.getByText('Xidmət seçin')).toBeInTheDocument();
    expect(sessionStorage.getItem('sheasy:booking:aynur-nails')).toContain('s1');
  });

  it('never stores the typed name or phone, and clears progress after booking', async () => {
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
      clientName: 'Gülnarə',
    });
    renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    await userEvent.type(screen.getByLabelText('Adınız'), 'Gülnarə');
    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501112233');

    const saved = sessionStorage.getItem('sheasy:booking:aynur-nails') ?? '';
    expect(saved).toContain('s1');
    expect(saved).not.toMatch(/Gülnarə|50\D?111|1112233/);

    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
    await screen.findByRole('heading', { name: /təsdiqləndi/ });
    expect(sessionStorage.getItem('sheasy:booking:aynur-nails')).toBeNull();
  });

  it('shows the address on step 1 only and never stores it (FB-11)', async () => {
    const address = 'Nümunə küç. 12';
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={{ ...master, address }} />);
    expect(screen.getByText(address)).toBeInTheDocument();

    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    expect(screen.queryByText(address)).not.toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    expect(screen.queryByText(address)).not.toBeInTheDocument();
    expect(
      decodeURIComponent(JSON.stringify([{ ...sessionStorage }, { ...localStorage }, window.location.href])),
    ).not.toContain('Nümunə');
  });

  // jsdom has no layout: the width is checked in a browser at 320 px.
  it('keeps the step counter on one line in the compact header (TECH-69)', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    expect(await screen.findByText('Addım 2 / 3')).toHaveClass('whitespace-nowrap');
    expect(screen.getByRole('button', { name: 'Geri' })).toHaveClass(
      'min-h-touch',
      'min-w-touch',
    );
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

    await fillAndSubmit();

    await waitFor(() =>
      expect(
        screen.getByText('Bu vaxt artıq tutulub. Başqa vaxt seçin'),
      ).toBeInTheDocument(),
    );
    expect(screen.getByText('Vaxt seçin')).toBeInTheDocument();
    // The taken slot is no longer selected.
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
  });

  describe('while the form is being sent (TECH-142)', () => {
    let fail: (e: unknown) => void;
    const back = () => screen.getByRole('button', { name: 'Geri' });
    const change = () => screen.getByRole('button', { name: 'Dəyiş' });
    const consent = () => screen.getByRole('checkbox');

    beforeEach(async () => {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking.mockReturnValue(new Promise((_, reject) => (fail = reject)));
      await openForm();
      await fillAndSubmit();
    });

    it('«Dəyiş», the consent with its link and «Geri» are off', async () => {
      const historyBack = jest.spyOn(window.history, 'back');
      for (const button of [change(), consent(), back()]) {
        expect(button).toBeDisabled();
        expect(button).toHaveClass('disabled:opacity-50');
        await userEvent.click(button);
      }
      expect(historyBack).not.toHaveBeenCalled();
      historyBack.mockRestore();
      expect(consent()).toBeChecked();
      expect(screen.getByText('Məlumatlarınız')).toBeInTheDocument();
      // No address: neither a tap nor the keyboard can open the policy.
      expect(screen.getByText('Məxfilik siyasəti')).not.toHaveAttribute('href');
    });

    it.each([
      ['429', new ApiError(429, 'BOOKING_LIMIT_REACHED')],
      ['400', new ApiError(400, 'VALIDATION_ERROR')],
      ['503', new ApiError(503, 'INTERNAL_ERROR')],
      ['no network', new TypeError('Failed to fetch')],
    ])('on again after %s, the form is kept', async (_l, err) => {
      await act(async () => fail(err));
      for (const button of [change(), consent(), back()]) expect(button).toBeEnabled();
      expect(screen.getByRole('link', { name: 'Məxfilik siyasəti' })).toHaveAttribute(
        'href',
        '/az/legal/privacy',
      );
      expect(screen.getByLabelText('Adınız')).toHaveValue('Leyla');
      expect(screen.getByLabelText('Telefon nömrəsi')).toHaveValue('50 123-45-67');
      expect(consent()).toBeChecked();
    });

    it('«Dəyiş» pressed, then 409 SLOT_UNAVAILABLE: step 2, not step 1', async () => {
      await userEvent.click(change());
      await act(async () => fail(new ApiError(409, 'SLOT_UNAVAILABLE')));
      expect(await screen.findByText('Vaxt seçin')).toBeInTheDocument();
      // Give a second step back time to arrive.
      await act(() => new Promise((r) => setTimeout(r, 50)));
      expect(new URLSearchParams(window.location.search).get('step')).toBe('2');
    });
  });

  it('keeps name, phone and consent while another time is picked after SLOT_UNAVAILABLE, in memory only', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockRejectedValue(new ApiError(409, 'SLOT_UNAVAILABLE'));
    await openForm();
    await fillAndSubmit();
    await userEvent.click(await screen.findByRole('option', { name: '12:15' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    expect(screen.getByLabelText('Adınız')).toHaveValue('Leyla');
    expect(screen.getByLabelText('Telefon nömrəsi')).toHaveValue('50 123-45-67');
    expect(screen.getByRole('checkbox')).toBeChecked();

    // An edit is kept too when the client goes for yet another time.
    await userEvent.type(screen.getByLabelText('Adınız'), ' M');
    await userEvent.click(screen.getByRole('button', { name: 'Dəyiş' }));
    await screen.findByText('Vaxt seçin');
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    expect(screen.getByLabelText('Adınız')).toHaveValue('Leyla M');
    await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
    await waitFor(() => expect(createBooking).toHaveBeenCalledTimes(2));
    expect(createBooking.mock.calls[1][1]).toMatchObject({
      clientName: 'Leyla M',
      clientPhone: '+994501234567',
      consentAccepted: true,
    });

    const stored = JSON.stringify([{ ...sessionStorage }, { ...localStorage }, window.location.href]);
    expect(stored).not.toMatch(/Leyla|1234567|123-45/);
  });

  describe('SERVICE_NOT_FOUND: the service was deleted or hidden meanwhile (ACC-W1)', () => {
    const goneText = 'Bu xidmət artıq mövcud deyil. Başqa xidmət seçin';
    const pedicure = { ...master.services[0], id: 's2', name: 'Pedikür' };
    const added = { ...master.services[0], id: 's3', name: 'Gel-lak' };
    const two = { ...master, services: [...master.services, pedicure] };

    async function submitGone() {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking.mockRejectedValue(new ApiError(404, 'SERVICE_NOT_FOUND'));
      renderWithIntl(<BookingFlow master={two} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await screen.findByText('Məlumatlarınız');
      await fillAndSubmit();
    }

    it('returns to the services with the text and a reloaded list; the form is kept', async () => {
      // A cached answer may still list the removed service.
      fetchMaster.mockResolvedValue({ ...two, services: [...two.services, added] });
      await submitGone();

      expect(await screen.findByRole('alert')).toHaveTextContent(goneText);
      expect(screen.getByText('Xidmət seçin')).toBeInTheDocument();
      expect(await screen.findByRole('button', { name: /Gel-lak/ })).toBeInTheDocument();
      expect(screen.queryByRole('button', { name: /Manikür/ })).not.toBeInTheDocument();
      expect(fetchMaster).toHaveBeenCalledWith('aynur-nails');
      await waitFor(() => expect(window.location.search).toBe(''));

      await userEvent.click(screen.getByRole('button', { name: /Pedikür/ }));
      await screen.findByText('Vaxt seçin');
      expect(screen.queryByText(goneText)).not.toBeInTheDocument();
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await userEvent.click(await screen.findByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
      await waitFor(() => expect(createBooking).toHaveBeenCalledTimes(2));
      const [first, second] = createBooking.mock.calls;
      expect(second[1]).toMatchObject({ serviceId: 's2', clientName: 'Leyla' });
      expect(second[2]).not.toBe(first[2]);
    });

    it('does the same when the slots request says so on step 2', async () => {
      fetchMaster.mockResolvedValue({ ...two, services: [...two.services, added] });
      fetchSlots.mockRejectedValueOnce(new ApiError(404, 'SERVICE_NOT_FOUND'));
      renderWithIntl(<BookingFlow master={two} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));

      expect(await screen.findByRole('alert')).toHaveTextContent(goneText);
      expect(await screen.findByRole('button', { name: /Gel-lak/ })).toBeInTheDocument();
      expect(screen.queryByRole('button', { name: /Manikür/ })).not.toBeInTheDocument();
      await waitFor(() => expect(window.location.search).toBe(''));

      fetchSlots.mockImplementation(slotsImpl);
      await userEvent.click(screen.getByRole('button', { name: /Pedikür/ }));
      expect(await screen.findByRole('option', { name: '12:00' })).toBeInTheDocument();
      expect(screen.queryByText(goneText)).not.toBeInTheDocument();
      expect(fetchMaster).toHaveBeenCalledTimes(1);
    });

    it('ignores a late slots 404 after the client left step 2', async () => {
      let fail = (_: unknown) => {};
      fetchSlots.mockReturnValueOnce(new Promise((_, reject) => (fail = reject)));
      renderWithIntl(<BookingFlow master={two} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await screen.findByText('Vaxt seçin');
      window.history.back();
      await screen.findByText('Xidmət seçin');
      const back = jest.spyOn(window.history, 'back');
      await act(async () => fail(new ApiError(404, 'SERVICE_NOT_FOUND')));
      expect(back).not.toHaveBeenCalled();
      expect(screen.queryByText(goneText)).not.toBeInTheDocument();
      back.mockRestore();
    });

    it('still drops the service when the reload fails', async () => {
      fetchMaster.mockRejectedValue(new TypeError('Failed to fetch'));
      await submitGone();
      expect(await screen.findByText(goneText)).toBeInTheDocument();
      expect(screen.getByRole('button', { name: /Pedikür/ })).toBeInTheDocument();
      expect(screen.queryByRole('button', { name: /Manikür/ })).not.toBeInTheDocument();
    });

    it('shows the unavailable page when it was the last service', async () => {
      fetchMaster.mockResolvedValue({ ...two, bookingAvailable: false, services: [] });
      await submitGone();
      expect(
        await screen.findByText('Usta hazırda online qeyd qəbul etmir'),
      ).toBeInTheDocument();
    });
  });

  it.each([
    ['a network error', new TypeError('Failed to fetch')],
    ['a 502 without JSON', new ApiError(502, 'INTERNAL_ERROR')],
    ['409 IDEMPOTENCY_CONFLICT', new ApiError(409, 'IDEMPOTENCY_CONFLICT')],
  ])(
    'SLOT_UNAVAILABLE after %s suggests calling the master and stays on the form (TECH-22)',
    async (_label, firstError) => {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking
        .mockRejectedValueOnce(firstError)
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      renderWithIntl(<BookingFlow master={master} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await screen.findByText('Məlumatlarınız');
      await userEvent.type(screen.getByLabelText('Adınız'), 'Leyla');
      await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
      await userEvent.click(screen.getByRole('checkbox'));
      await userEvent.click(
        screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
      );
      await userEvent.click(await screen.findByRole('button', { name: 'Yenidən cəhd et' }));

      expect(
        await screen.findByText(/ustaya özünüz bildiyiniz yolla yazın/),
      ).toBeInTheDocument();
      expect(screen.getByText('Məlumatlarınız')).toBeInTheDocument();
      expect(
        screen.queryByText('Bu vaxt artıq tutulub. Başqa vaxt seçin'),
      ).not.toBeInTheDocument();
      expect(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' })).toBeDisabled();
      expect(createBooking).toHaveBeenCalledTimes(2);
    },
  );

  it('isolates master, service and client names with <bdi> on every step (TECH-43)', async () => {
    const rtl: PublicMaster = {
      ...master,
      displayName: 'سارا 2',
      services: [{ ...master.services[0], name: 'مانیکور 3' }],
    };
    fetchSlots.mockImplementation(slotsImpl);
    createBooking.mockResolvedValue({
      bookingId: 'b1',
      status: 'confirmed',
      master: { displayName: 'سارا 2', phoneNumber: '+994501234567' },
      serviceName: 'مانیکور 3',
      durationMinutes: 45,
      priceAmount: '30.00',
      currency: 'AZN',
      startsAt: '2026-12-01T08:00:00Z',
      endsAt: '2026-12-01T08:45:00Z',
      localDate: '2026-12-01',
      localTime: '12:00',
      clientName: 'דנה',
    });
    const allIsolated = (text: string) => {
      const els = screen.getAllByText(text, { selector: 'bdi' });
      expect(els.length).toBeGreaterThan(0);
      // No occurrence outside a <bdi>.
      expect(screen.queryAllByText(text, { selector: ':not(bdi)' })).toHaveLength(0);
    };
    renderWithIntl(<BookingFlow master={rtl} />);
    allIsolated('سارا 2');
    allIsolated('مانیکور 3');

    await userEvent.click(screen.getByRole('button', { name: /مانیکور 3/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    allIsolated('سارا 2');
    allIsolated('مانیکور 3');

    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    allIsolated('مانیکور 3');
    expect(screen.getByLabelText('Adınız')).toHaveAttribute('dir', 'auto');

    await userEvent.type(screen.getByLabelText('Adınız'), 'דנה');
    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
    await screen.findByRole('heading', { name: /təsdiqləndi/ });
    allIsolated('سارا 2');
    allIsolated('مانیکور 3');
    allIsolated('דנה');
  });

  describe('Idempotency-Key on retry', () => {
    const keyOf = (call: number) => createBooking.mock.calls[call][2];
    async function submitTwice(firstError: Error, editPhone = false) {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking
        .mockRejectedValueOnce(firstError)
        .mockRejectedValueOnce(new TypeError('Failed to fetch'));
      renderWithIntl(<BookingFlow master={master} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await screen.findByText('Məlumatlarınız');
      await userEvent.type(screen.getByLabelText('Adınız'), 'Leyla');
      const phone = screen.getByLabelText('Telefon nömrəsi');
      await userEvent.type(phone, '501234567');
      await userEvent.click(screen.getByRole('checkbox'));
      await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
      await waitFor(() => expect(createBooking).toHaveBeenCalledTimes(1));
      if (editPhone) {
        await userEvent.clear(phone);
        await userEvent.type(phone, '551234567');
      }
      await userEvent.click(await screen.findByRole('button', { name: /Yenidən cəhd et|Qeydiyyatı təsdiqlə/ }));
      await waitFor(() => expect(createBooking).toHaveBeenCalledTimes(2));
    }

    it('keeps the key after a 502', async () => {
      await submitTwice(new ApiError(502, 'INTERNAL_ERROR'));
      expect(keyOf(1)).toBe(keyOf(0));
    });

    it('keeps the key after a network error', async () => {
      await submitTwice(new TypeError('Failed to fetch'));
      expect(keyOf(1)).toBe(keyOf(0));
    });

    it('keeps the key after 409 IDEMPOTENCY_CONFLICT (first request still running)', async () => {
      await submitTwice(new ApiError(409, 'IDEMPOTENCY_CONFLICT'));
      expect(keyOf(1)).toBe(keyOf(0));
    });

    it.each([
      ['400', new ApiError(400, 'VALIDATION_ERROR')],
      ['400 CAPTCHA_INVALID', new ApiError(400, 'CAPTCHA_INVALID')],
    ])('gets a new key after a definite %s', async (_s, err) => {
      await submitTwice(err);
      expect(keyOf(1)).not.toBe(keyOf(0));
    });

    it('gets a new key after a definite 409 BOOKING_UNAVAILABLE (no retry button)', async () => {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking.mockRejectedValueOnce(new ApiError(409, 'BOOKING_UNAVAILABLE'));
      await openForm();
      await fillAndSubmit();
      await screen.findByText('Usta hazırda online qeyd qəbul etmir');
      const stored = JSON.parse(
        sessionStorage.getItem('sheasy:booking:aynur-nails:attempt') ?? 'null',
      );
      expect(typeof stored?.key).toBe('string');
      expect(stored.key).not.toBe(keyOf(0));
    });

    it('gets a new key when the form data change after a 502', async () => {
      await submitTwice(new ApiError(502, 'INTERNAL_ERROR'), true);
      expect(keyOf(1)).not.toBe(keyOf(0));
    });

    // TECH-85
    describe('banner text: no internet vs. no answer', () => {
      const OFFLINE = 'İnternet bağlantısı yoxdur. Yenidən cəhd edin';
      const GENERIC = 'Xəta baş verdi. Yenidən cəhd edin';
      const onLine = jest.spyOn(window.navigator, 'onLine', 'get');
      afterAll(() => onLine.mockRestore());

      it.each([
        ['B-1: offline', false, new TypeError('Failed to fetch'), OFFLINE, GENERIC],
        ['B-2: online, no answer', true, new TypeError('Failed to fetch'), GENERIC, OFFLINE],
        ['B-2: online, 503', true, new ApiError(503, 'INTERNAL_ERROR'), GENERIC, OFFLINE],
      ])('%s; form, time and key are kept, retry works', async (_n, online, err, shown, hidden) => {
        onLine.mockReturnValue(online);
        fetchSlots.mockImplementation(slotsImpl);
        createBooking.mockRejectedValueOnce(err).mockRejectedValueOnce(err);
        await openForm();
        await fillAndSubmit();

        expect(await screen.findByText(shown)).toBeInTheDocument();
        expect(screen.queryByText(hidden)).toBeNull();
        expect(screen.getByLabelText('Adınız')).toHaveValue('Leyla');
        expect(screen.getByLabelText('Telefon nömrəsi')).toHaveValue('50 123-45-67');
        expect(screen.getByRole('checkbox')).toBeChecked();

        await userEvent.click(screen.getByRole('button', { name: 'Yenidən cəhd et' }));
        await waitFor(() => expect(createBooking).toHaveBeenCalledTimes(2));
        expect(createBooking.mock.calls[1]).toEqual(createBooking.mock.calls[0]);
      });
    });
  });

  it('after «call the master», another slot is a fresh attempt: banner gone, new key, plain slot-taken (TECH-22)', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    createBooking
      .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
      .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'))
      .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
    renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    await userEvent.type(screen.getByLabelText('Adınız'), 'Leyla');
    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
    await userEvent.click(await screen.findByRole('button', { name: 'Yenidən cəhd et' }));
    await screen.findByText(/qeydiniz artıq alınıb/);

    window.history.back();
    await userEvent.click(await screen.findByRole('option', { name: '12:15' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    expect(screen.queryByText(/qeydiniz artıq alınıb/)).not.toBeInTheDocument();
    const cta = screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' });
    expect(cta).toBeEnabled();
    await userEvent.click(cta);

    // No unanswered attempt for 12:15: an ordinary «slot taken», back to step 2.
    await screen.findByText('Vaxt seçin');
    expect(screen.queryByText(/qeydiniz artıq alınıb/)).not.toBeInTheDocument();
    const keys = createBooking.mock.calls.map((c) => c[2]);
    expect(keys[1]).toBe(keys[0]);
    expect(keys[2]).not.toBe(keys[1]);
  });

  it('browser Back from step 3 returns to step 2 with the service and slot kept', async () => {
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={master} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    expect(window.location.search).toBe('?step=2');
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
    await screen.findByText('Məlumatlarınız');
    expect(window.location.search).toBe('?step=3');

    window.history.back();
    await screen.findByText('Vaxt seçin');
    expect(window.location.search).toBe('?step=2');
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeEnabled();

    window.history.back();
    await screen.findByText('Xidmət seçin');
  });

  describe('a screen opened by a move forward starts at its top (TECH-166)', () => {
    const page = document.documentElement;
    afterEach(() => {
      page.scrollTop = 0;
    });
    const scrollDown = () => {
      page.scrollTop = 500;
    };

    it('service chosen', async () => {
      fetchSlots.mockImplementation(slotsImpl);
      renderWithIntl(<BookingFlow master={master} />);
      scrollDown();
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await screen.findByText('Vaxt seçin');
      expect(page.scrollTop).toBe(0);
    });

    it('«Davam et»; picking a time does not move the page', async () => {
      fetchSlots.mockImplementation(slotsImpl);
      renderWithIntl(<BookingFlow master={master} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      const time = await screen.findByRole('option', { name: '12:00' });
      scrollDown();
      await userEvent.click(time);
      expect(page.scrollTop).toBe(500);
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await screen.findByText('Məlumatlarınız');
      expect(page.scrollTop).toBe(0);
    });

    it('not after a failed submit; after the booking is confirmed', async () => {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking.mockRejectedValueOnce(new ApiError(503, 'INTERNAL_ERROR'));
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
      await openForm();
      scrollDown();
      await fillAndSubmit();
      const retry = await screen.findByRole('button', { name: 'Yenidən cəhd et' });
      expect(page.scrollTop).toBe(500);
      await userEvent.click(retry);
      await screen.findByRole('heading', { name: /təsdiqləndi/ });
      expect(page.scrollTop).toBe(0);
    });

    it('not on Back, nor on the return after SLOT_UNAVAILABLE', async () => {
      fetchSlots.mockImplementation(slotsImpl);
      createBooking.mockRejectedValue(new ApiError(409, 'SLOT_UNAVAILABLE'));
      await openForm();
      scrollDown();
      await fillAndSubmit();
      await screen.findByText('Vaxt seçin');
      expect(page.scrollTop).toBe(500);
      window.history.back();
      await screen.findByText('Xidmət seçin');
      expect(page.scrollTop).toBe(500);
    });
  });

  it('a direct ?step=3 without a selection shows step 1', async () => {
    window.history.replaceState(null, '', '/az/aynur-nails?step=3');
    fetchSlots.mockImplementation(slotsImpl);
    renderWithIntl(<BookingFlow master={master} />);
    expect(screen.getByText('Xidmət seçin')).toBeInTheDocument();

    // The stale entry is replaced, not stacked on.
    const len = window.history.length;
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await screen.findByText('Vaxt seçin');
    expect(window.location.search).toBe('?step=2');
    expect(window.history.length).toBe(len);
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
    await fillAndSubmit();

    await waitFor(() =>
      expect(
        screen.getByRole('heading', { name: /təsdiqləndi/ }),
      ).toBeInTheDocument(),
    );
    // Master phone shown as a tel: link; no cancel/reschedule control.
    const call = screen.getByRole('link', { name: /Zəng et/ });
    expect(call).toHaveAttribute('href', 'tel:+994501234567');
  });

  describe('«maybe booked» attempt across a re-pick and a reload (TECH-45)', () => {
    const keys = () => createBooking.mock.calls.map((c) => c[2]);
    const confirmed = {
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
      clientName: 'Aynur',
    };
    async function fillAndSubmit(phone = '501234567') {
      await screen.findByText('Məlumatlarınız');
      await userEvent.type(screen.getByLabelText('Adınız'), 'Aynur');
      await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), phone);
      await userEvent.click(screen.getByRole('checkbox'));
      await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
    }
    async function firstAttempt() {
      fetchSlots.mockImplementation(slotsImpl);
      const view = renderWithIntl(<BookingFlow master={master} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await fillAndSubmit();
      await screen.findByRole('button', { name: 'Yenidən cəhd et' });
      return view;
    }

    it('the same slot picked again keeps the flag and the key', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      await firstAttempt();
      await userEvent.click(screen.getByRole('button', { name: 'Yenidən cəhd et' }));
      await screen.findByText(/qeydiniz artıq alınıb/);

      window.history.back();
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      // The form is kept after «slot taken».
      await userEvent.click(await screen.findByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));

      // Still «maybe booked», not «slot taken» and back to step 2.
      await screen.findByText(/qeydiniz artıq alınıb/);
      expect(screen.getByText('Məlumatlarınız')).toBeInTheDocument();
      expect(keys()).toEqual([keys()[0], keys()[0], keys()[0]]);
    });

    it('a reload keeps the key and the flag, without personal data', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      const first = await firstAttempt();
      const stored = JSON.stringify({ ...sessionStorage });
      expect(stored).toContain(keys()[0]);
      expect(stored).not.toMatch(/501234567|Aynur/);

      first.unmount();
      drafts.clear(); // a reload drops the page memory
      renderWithIntl(<BookingFlow master={master} />);
      await fillAndSubmit();

      await screen.findByText(/qeydiniz artıq alınıb/);
      expect(keys()[1]).toBe(keys()[0]);
    });

    it('after a reload, other data on the restored key get a new key', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(409, 'IDEMPOTENCY_CONFLICT'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      const first = await firstAttempt();
      first.unmount();
      drafts.clear(); // a reload drops the page memory
      renderWithIntl(<BookingFlow master={master} />);
      await fillAndSubmit('551234567');
      await userEvent.click(await screen.findByRole('button', { name: 'Yenidən cəhd et' }));

      await screen.findByText(/qeydiniz artıq alınıb/);
      expect(keys()[1]).toBe(keys()[0]);
      expect(keys()[2]).not.toBe(keys()[1]);
    });

    it('a definite answer clears the stored attempt', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockResolvedValueOnce(confirmed);
      await firstAttempt();
      expect(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')).not.toBeNull();
      await userEvent.click(screen.getByRole('button', { name: 'Yenidən cəhd et' }));
      await screen.findByRole('heading', { name: /təsdiqləndi/ });
      expect(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')).toBeNull();
    });

    // QA (Idrak): AC-2 end to end — the replay on the same key confirms.
    it('the same slot again after «maybe booked» replays to the confirmation', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'))
        .mockResolvedValueOnce(confirmed);
      await firstAttempt();
      await userEvent.click(screen.getByRole('button', { name: 'Yenidən cəhd et' }));
      await screen.findByText(/qeydiniz artıq alınıb/);

      window.history.back();
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      // The form is kept after «slot taken».
      await userEvent.click(await screen.findByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));

      await screen.findByRole('heading', { name: /təsdiqləndi/ });
      expect(new Set(keys()).size).toBe(1);
      expect(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')).toBeNull();
    });

    it('another slot after «maybe booked» is a fresh attempt (new key, no flag)', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      await firstAttempt();
      await userEvent.click(screen.getByRole('button', { name: 'Yenidən cəhd et' }));
      await screen.findByText(/qeydiniz artıq alınıb/);

      window.history.back();
      await userEvent.click(await screen.findByRole('option', { name: '12:15' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      // The form is kept after «slot taken».
      await userEvent.click(await screen.findByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));

      // Plain «slot taken»: back to step 2, not the «maybe booked» banner.
      await screen.findByText('Vaxt seçin');
      expect(screen.queryByText(/qeydiniz artıq alınıb/)).not.toBeInTheDocument();
      expect(keys()[2]).not.toBe(keys()[0]);
    });

    it('a reload, then a 2nd and a 3rd retry keep one key up to the confirmation', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(503, 'INTERNAL_ERROR'))
        .mockResolvedValueOnce(confirmed);
      const first = await firstAttempt();
      first.unmount();
      drafts.clear(); // a reload drops the page memory
      renderWithIntl(<BookingFlow master={master} />);
      await fillAndSubmit();
      await userEvent.click(await screen.findByRole('button', { name: 'Yenidən cəhd et' }));

      await screen.findByRole('heading', { name: /təsdiqləndi/ });
      expect(keys()).toHaveLength(3);
      expect(new Set(keys()).size).toBe(1);
      expect(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')).toBeNull();
    });

    it('another master’s page does not pick up the stored attempt', async () => {
      createBooking
        .mockRejectedValueOnce(new ApiError(502, 'INTERNAL_ERROR'))
        .mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      const first = await firstAttempt();
      first.unmount();
      drafts.clear(); // a reload drops the page memory
      window.history.pushState({}, '', '/az/other');

      renderWithIntl(<BookingFlow master={{ ...master, slug: 'other' }} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await fillAndSubmit();

      expect(createBooking.mock.calls[1][0]).toBe('other');
      expect(keys()[1]).not.toBe(keys()[0]);
      // No flag there either: a plain «slot taken».
      await screen.findByText('Vaxt seçin');
      expect(screen.queryByText(/qeydiniz artıq alınıb/)).not.toBeInTheDocument();
      expect(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')).not.toBeNull();
    });

    it('a corrupt stored attempt is ignored (fresh key, no crash)', async () => {
      sessionStorage.setItem('sheasy:booking:aynur-nails:attempt', '{not json');
      createBooking.mockRejectedValueOnce(new ApiError(409, 'SLOT_UNAVAILABLE'));
      fetchSlots.mockImplementation(slotsImpl);
      renderWithIntl(<BookingFlow master={master} />);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
      await fillAndSubmit();

      expect(typeof keys()[0]).toBe('string');
      await screen.findByText('Vaxt seçin');
      expect(screen.queryByText(/qeydiniz artıq alınıb/)).not.toBeInTheDocument();
    });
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

    expect(await screen.findByText(text, { selector: '[role=alert]' })).toBeInTheDocument();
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
    await screen.findByText('Adınızı düzgün daxil edin', { selector: '[role=alert]' });

    window.history.back();
    await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
    await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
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

      expect(await screen.findByText(FORMAT, { selector: '[role=alert]' })).toBeInTheDocument();
      expect(screen.getByText(PHONE, { selector: '[role=alert]' })).toBeInTheDocument();

      await userEvent.type(screen.getByLabelText('Adınız'), 'a');
      expect(screen.queryByText(FORMAT)).not.toBeInTheDocument();
      expect(screen.getByText(PHONE, { selector: '[role=alert]' })).toBeInTheDocument();
      expect(screen.getByRole('button', { name: CTA })).toBeDisabled();
    });

    it('resubmits the corrected name once, with a new Idempotency-Key', async () => {
      createBooking.mockRejectedValueOnce(invalid(nameFormat));
      createBooking.mockReturnValue(new Promise(() => {}));
      await openForm();
      await fillAndSubmit(undefined, 'leyla@salon');
      await screen.findByText(FORMAT, { selector: '[role=alert]' });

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
      await screen.findByText(FORMAT, { selector: '[role=alert]' });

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

  describe('a rejection after a language switch keeps the page language (CAND-W1)', () => {
    const texts = { az, ru };
    type Lang = keyof typeof texts;
    const services = [
      { ...master.services[0] },
      { ...master.services[0], id: 's2', name: 'Pedikür' },
    ];
    const view = (l: Lang) =>
      render(
        <NextIntlClientProvider locale={l} messages={texts[l]}>
          <BookingFlow master={{ ...master, services }} />
        </NextIntlClientProvider>,
      );
    // What LocaleSwitch does: router.replace keeps `?step=`, drops the custom
    // history state, and the [locale] segment remounts the page.
    const switchTo = (l: Lang, from: ReturnType<typeof view>) => {
      from.unmount();
      window.history.replaceState(null, '', `/${l}/aynur-nails${window.location.search}`);
      return view(l);
    };
    const button = (name: string) => screen.findByRole('button', { name });
    const settle = () => act(() => new Promise((r) => setTimeout(r, 50)));

    async function toForm(l: Lang) {
      window.history.pushState(null, '', `/${l}/aynur-nails`);
      const v = view(l);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(await button(texts[l].steps.continue));
      await screen.findByText(texts[l].steps.step_details);
      return v;
    }
    async function submit(l: Lang) {
      const m = texts[l].form;
      await userEvent.type(screen.getByLabelText(m.name), 'Leyla');
      await userEvent.type(screen.getByLabelText(m.phone), '501234567');
      await userEvent.click(screen.getByRole('checkbox'));
      await userEvent.click(await button(m.cta));
    }

    beforeEach(() => fetchSlots.mockImplementation(slotsImpl));

    it.each([
      ['az', 'ru'],
      ['ru', 'az'],
    ] as const)('%s → %s, time taken: message, language and form stay', async (from, to) => {
      createBooking.mockRejectedValue(new ApiError(409, 'SLOT_UNAVAILABLE'));
      switchTo(to, await toForm(from));
      await submit(to);

      expect(await screen.findByText(texts[to].time.slot_taken)).toBeInTheDocument();
      await settle();
      expect(window.location.pathname).toBe(`/${to}/aynur-nails`);
      expect(window.location.search).toBe('?step=2');
      await userEvent.click(await screen.findByRole('option', { name: '12:15' }));
      await userEvent.click(await button(texts[to].steps.continue));
      expect(await screen.findByLabelText(texts[to].form.name)).toHaveValue('Leyla');

      // Rejected again: the entry behind is in this language now, so go back to it.
      const len = window.history.length;
      await userEvent.click(await button(texts[to].form.cta));
      await screen.findByText(texts[to].steps.choose_time);
      await settle();
      expect(window.location.pathname).toBe(`/${to}/aynur-nails`);
      expect(window.history.length).toBe(len);
      expect(createBooking).toHaveBeenCalledTimes(2);
    });

    it.each([
      ['az', 'ru'],
      ['ru', 'az'],
    ] as const)('%s → %s, service gone on submit: message, language and list', async (from, to) => {
      createBooking.mockRejectedValue(new ApiError(404, 'SERVICE_NOT_FOUND'));
      fetchMaster.mockResolvedValue({ ...master, services });
      switchTo(to, await toForm(from));
      await submit(to);

      expect(await screen.findByRole('alert')).toHaveTextContent(
        texts[to].errors.service_unavailable,
      );
      await settle();
      expect(window.location.pathname).toBe(`/${to}/aynur-nails`);
      expect(window.location.search).toBe('?step=1');
      expect(screen.queryByRole('button', { name: /Manikür/ })).not.toBeInTheDocument();
      expect(fetchMaster).toHaveBeenCalledTimes(1);
      await userEvent.click(screen.getByRole('button', { name: /Pedikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(await button(texts[to].steps.continue));
      expect(await screen.findByLabelText(texts[to].form.name)).toHaveValue('Leyla');
    });

    it('service gone on step 2 after a switch there', async () => {
      window.history.pushState(null, '', '/az/aynur-nails');
      const v = view('az');
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await screen.findByRole('option', { name: '12:00' });
      fetchSlots.mockRejectedValue(new ApiError(404, 'SERVICE_NOT_FOUND'));
      fetchMaster.mockResolvedValue({ ...master, services });
      switchTo('ru', v);

      expect(await screen.findByRole('alert')).toHaveTextContent(
        ru.errors.service_unavailable,
      );
      await settle();
      expect(window.location.pathname).toBe('/ru/aynur-nails');
      expect(screen.queryByRole('button', { name: /Manikür/ })).not.toBeInTheDocument();
    });

    it('service gone on submit after a switch on step 2: step 1 behind is in the old language', async () => {
      window.history.pushState(null, '', '/az/aynur-nails');
      const v = view('az');
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await screen.findByRole('option', { name: '12:00' });
      switchTo('ru', v);
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(await button(ru.steps.continue));
      createBooking.mockRejectedValue(new ApiError(404, 'SERVICE_NOT_FOUND'));
      fetchMaster.mockResolvedValue({ ...master, services });
      await submit('ru');

      expect(await screen.findByRole('alert')).toHaveTextContent(
        ru.errors.service_unavailable,
      );
      await settle();
      expect(window.location.pathname).toBe('/ru/aynur-nails');
    });
  });

  describe('TECH-64 web tails', () => {
    const CTA = 'Qeydiyyatı təsdiqlə';
    const RETRY = 'Yenidən cəhd et';
    const UNAVAILABLE = 'Usta hazırda online qeyd qəbul etmir';
    const GENERIC = 'Xəta baş verdi. Yenidən cəhd edin';
    const nameInput = () => screen.getByLabelText('Adınız');
    const phoneInput = () => screen.getByLabelText('Telefon nömrəsi');
    const keys = () => createBooking.mock.calls.map((c) => c[2]);
    const view = (locale: 'az' | 'ru' | 'en', messages: object, slug = 'aynur-nails') =>
      render(
        <NextIntlClientProvider locale={locale} messages={messages as typeof az}>
          <BookingFlow master={{ ...master, slug }} />
        </NextIntlClientProvider>,
      );
    const expectForm = (name: string, phone: string, consent: boolean) => {
      expect(nameInput()).toHaveValue(name);
      expect(phoneInput()).toHaveValue(phone);
      expect(screen.getByRole('checkbox')).toHaveAttribute('aria-checked', String(consent));
    };
    async function fill() {
      await userEvent.type(nameInput(), 'Aysel');
      await userEvent.type(phoneInput(), '501234567');
      await userEvent.click(screen.getByRole('checkbox'));
    }

    beforeEach(() => fetchSlots.mockImplementation(slotsImpl));

    it.each([
      ['az', az, 'Qeyd alınmadı. Səhifəni yeniləyin və yenidən cəhd edin'],
      ['ru', ru, 'Запись не прошла. Обновите страницу и попробуйте снова'],
      ['en', en, "The booking didn't go through. Reload the page and try again"],
    ] as const)('W-1: BOOKING_REJECTED in %s has its own text and no retry', async (l, m, text) => {
      createBooking.mockRejectedValue(new ApiError(422, 'BOOKING_REJECTED'));
      view(l, m);
      await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
      await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
      await userEvent.click(screen.getByRole('button', { name: m.steps.continue }));
      await userEvent.type(await screen.findByLabelText(m.form.name), 'Aysel');
      await userEvent.type(screen.getByLabelText(m.form.phone), '501234567');
      await userEvent.click(screen.getByRole('checkbox'));
      await userEvent.click(screen.getByRole('button', { name: m.form.cta }));

      expect(await screen.findByRole('alert')).toHaveTextContent(text);
      expect(screen.queryByRole('button', { name: m.form.retry })).not.toBeInTheDocument();
      expect(screen.getByRole('button', { name: m.form.cta })).toBeDisabled();
      expect(screen.getByLabelText(m.form.name)).toHaveValue('Aysel');
      expect(screen.getByLabelText(m.form.phone)).toHaveValue('50 123-45-67');
      expect(screen.getByRole('checkbox')).toBeChecked();

      // A reload restores the step without the banner; the next key is new.
      const stored = JSON.parse(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')!);
      expect(stored.unanswered).toBe(false);
      expect(stored.key).not.toBe(keys()[0]);
    });

    it('W-2: VALIDATION_ERROR for the phone only', async () => {
      createBooking.mockRejectedValue(
        new ApiError(400, 'VALIDATION_ERROR', '', {
          fields: [{ field: 'clientPhone', code: 'pattern' }],
        }),
      );
      await openForm();
      await fill();
      await userEvent.click(screen.getByRole('button', { name: CTA }));

      expect(await screen.findByRole('alert')).toHaveTextContent('Mobil nömrəni düzgün daxil edin');
      expect(phoneInput()).toHaveAttribute('aria-invalid', 'true');
      expect(screen.queryByText('Məlumatları yoxlayın və yenidən göndərin')).not.toBeInTheDocument();
      expectForm('Aysel', '50 123-45-67', true);
      expect(screen.getByRole('button', { name: CTA })).toBeDisabled();

      await userEvent.type(phoneInput(), '{Backspace}8');
      expect(screen.queryByRole('alert')).not.toBeInTheDocument();
      await userEvent.click(screen.getByRole('button', { name: CTA }));
      await waitFor(() => expect(createBooking).toHaveBeenCalledTimes(2));
      expect(createBooking.mock.calls[1][1].clientPhone).toBe('+994501234568');
      expect(keys()[1]).not.toBe(keys()[0]);
    });

    it.each([
      [
        'a contact in the name',
        new ApiError(400, 'VALIDATION_ERROR', '', { fields: [{ field: 'clientName', code: 'format' }] }),
        'leyla@salon',
        'Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır',
      ],
      ['PHONE_NOT_ALLOWED', new ApiError(400, 'PHONE_NOT_ALLOWED'), 'Aysel', 'Mobil nömrəni düzgün daxil edin'],
    ])('W-3: the hint repeats the server field error: %s', async (_l, error, name, text) => {
      createBooking.mockRejectedValue(error);
      await openForm();
      await fillAndSubmit(undefined, name);
      // Under the field and under the disabled CTA.
      await waitFor(() => expect(screen.getAllByText(text)).toHaveLength(2));
    });

    describe('W-4: the form is kept in page memory', () => {
      it('Back and Forward, then «Dəyiş» and another time', async () => {
        await openForm();
        await fill();
        window.history.back();
        await screen.findByText('Vaxt seçin');
        window.history.forward();
        await screen.findByText('Məlumatlarınız');
        expectForm('Aysel', '50 123-45-67', true);
        expect(screen.queryByRole('alert')).not.toBeInTheDocument();

        await userEvent.click(screen.getByRole('button', { name: 'Dəyiş' }));
        await userEvent.click(await screen.findByRole('option', { name: '12:15' }));
        await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
        await screen.findByText('Məlumatlarınız');
        expectForm('Aysel', '50 123-45-67', true);
      });

      it('a language switch keeps it, storage and URL never get it', async () => {
        const first = view('az', az);
        await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
        await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
        await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
        await screen.findByText('Məlumatlarınız');
        await fill();
        window.history.back();
        await screen.findByText('Vaxt seçin');
        window.history.forward();
        await screen.findByText('Məlumatlarınız');

        first.unmount();
        window.history.replaceState(null, '', '/ru/aynur-nails?step=3');
        view('ru', ru);
        expect(screen.getByLabelText(ru.form.name)).toHaveValue('Aysel');
        expect(screen.getByLabelText(ru.form.phone)).toHaveValue('50 123-45-67');
        expect(screen.getByRole('checkbox')).toBeChecked();

        const kept = decodeURIComponent(
          JSON.stringify([
            { ...sessionStorage },
            { ...localStorage },
            document.cookie,
            window.location.href,
            window.history.state,
          ]),
        );
        expect(kept).toContain('s1'); // the selection is there, so the check is not empty
        expect(kept).not.toMatch(/Aysel/);
        expect(kept.replace(/[\s-]/g, '')).not.toMatch(/501234567|1234567/);
      });

      it('is empty for another master, and after a booking', async () => {
        const first = view('az', az);
        await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
        await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
        await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
        await screen.findByText('Məlumatlarınız');
        await fill();
        first.unmount();

        const again = async (slug: string) => {
          window.history.pushState(null, '', `/az/${slug}`);
          const v = view('az', az, slug);
          await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
          await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
          await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
          await screen.findByText('Məlumatlarınız');
          return v;
        };
        const other = await again('other-master');
        expectForm('', '', false);
        other.unmount();

        const back = await again('aynur-nails');
        expectForm('Aysel', '50 123-45-67', true);
        createBooking.mockResolvedValue({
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
          clientName: 'Aysel',
        });
        await userEvent.click(screen.getByRole('button', { name: CTA }));
        await screen.findByRole('heading', { name: /təsdiqləndi/ });
        back.unmount();
        await again('aynur-nails');
        expectForm('', '', false);
      });
    });

    describe('W-8: the master is gone or closed booking', () => {
      it('step 3, 404 MASTER_NOT_FOUND', async () => {
        createBooking.mockRejectedValue(new ApiError(404, 'MASTER_NOT_FOUND'));
        await openForm();
        await fill();
        await userEvent.click(screen.getByRole('button', { name: CTA }));
        expect(await screen.findByRole('alert')).toHaveTextContent(UNAVAILABLE);
        expect(screen.queryByRole('button', { name: RETRY })).not.toBeInTheDocument();
        expect(screen.getByRole('button', { name: CTA })).toBeDisabled();
        const stored = JSON.parse(sessionStorage.getItem('sheasy:booking:aynur-nails:attempt')!);
        expect(stored.key).not.toBe(keys()[0]);
      });

      it.each([
        ['404 MASTER_NOT_FOUND', new ApiError(404, 'MASTER_NOT_FOUND')],
        ['409 BOOKING_UNAVAILABLE', new ApiError(409, 'BOOKING_UNAVAILABLE')],
      ])('step 2, slots answer %s', async (_l, error) => {
        // The first week is empty, the next one gets the answer: no request loop.
        fetchSlots
          .mockResolvedValueOnce({ days: [] })
          .mockImplementation(async () => {
            await new Promise((r) => setTimeout(r, 10)); // like a real network
            throw error;
          });
        renderWithIntl(<BookingFlow master={master} />);
        await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
        expect(await screen.findByText(UNAVAILABLE)).toBeInTheDocument();
        expect(screen.queryByText(GENERIC)).not.toBeInTheDocument();
        expect(screen.queryByRole('button', { name: RETRY })).not.toBeInTheDocument();
        expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
        await act(() => new Promise((r) => setTimeout(r, 50)));
        expect(fetchSlots.mock.calls.map((c) => c[2])).toHaveLength(2);
      });

      it('step 2: «Davam et» is off for a time picked before', async () => {
        renderWithIntl(<BookingFlow master={master} />);
        await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
        await userEvent.click(await screen.findByRole('option', { name: '12:00' }));
        expect(screen.getByRole('button', { name: 'Davam et' })).toBeEnabled();
        fetchSlots.mockRejectedValue(new ApiError(404, 'MASTER_NOT_FOUND'));
        const ribbon = screen.getByRole('listbox', { name: 'Vaxt seçin' });
        await userEvent.click(ribbon.querySelectorAll('button')[12]);
        expect(await screen.findByText(UNAVAILABLE)).toBeInTheDocument();
        expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
      });

      it.each([
        ['a network error', new TypeError('Failed to fetch')],
        ['a 502', new ApiError(502, 'INTERNAL_ERROR')],
      ])('step 2, %s keeps the retry', async (_l, error) => {
        fetchSlots.mockRejectedValueOnce(error);
        renderWithIntl(<BookingFlow master={master} />);
        await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
        expect(await screen.findByText(GENERIC)).toBeInTheDocument();
        await userEvent.click(screen.getByRole('button', { name: RETRY }));
        expect(await screen.findByRole('option', { name: '12:00' })).toBeInTheDocument();
      });
    });
  });
});
