import { readFileSync } from 'fs';
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import userEvent from '@testing-library/user-event';
import { BookingFlow, drafts } from '../BookingFlow';
import { addDays, daysBetween, todayInBaku } from '../dates';
import { ApiError } from '@/lib/api-client';
import { formatLongDate } from '@/lib/format';
import type { PublicMaster } from '@/lib/types';
import az from '../../../../messages/az.json';
import ru from '../../../../messages/ru.json';
import en from '../../../../messages/en.json';

const texts = { az, ru, en };
type Lang = keyof typeof texts;

// TECH-136, rules 2, 3, 4, 6 and 8.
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
    useRouter: () => ({ replace: jest.fn() }),
    useSearchParams: () =>
      new URLSearchParams(useSyncExternalStore(subscribe, () => window.location.search)),
  };
});
for (const m of ['pushState', 'replaceState'] as const) {
  const orig = window.history[m].bind(window.history);
  window.history[m] = (...args: Parameters<History['pushState']>) => {
    orig(...args);
    window.dispatchEvent(new Event('test:urlchange'));
  };
}

const createBooking = jest.fn();
const fetchSlots = jest.fn();
jest.mock('@/lib/api-client', () => ({
  ...jest.requireActual('@/lib/api-client'),
  fetchSlots: (...a: unknown[]) => fetchSlots(...a),
  createBooking: (...a: unknown[]) => createBooking(...a),
}));

const master: PublicMaster = {
  slug: 'aynur-nails',
  displayName: 'Aynur',
  sectors: ['manicure'],
  timezone: 'Asia/Baku',
  bookingAvailable: true,
  captchaRequired: false,
  services: [
    { id: 's1', name: 'Manikür', durationMinutes: 45, priceAmount: '30.00', currency: 'AZN' },
  ],
};
const today = todayInBaku();
const date = (n: number) => addDays(today, n);
const label = (n: number, l: Lang = 'az') => formatLongDate(date(n), l);

/** Free times («HH:mm») per day number; one entry per date, as in the API. */
let free: Record<number, string[]>;
beforeEach(() => {
  fetchSlots.mockReset().mockImplementation(async (_s, _i, from: string, to: string) => {
    const days = [];
    for (let d = from; d <= to; d = addDays(d, 1)) {
      days.push({
        date: d,
        slots: (free[daysBetween(today, d)] ?? []).map((localTime) => ({
          startsAt: `${d}T${localTime}`,
          localTime,
        })),
      });
    }
    return { days };
  });
  createBooking.mockReset();
  drafts.clear();
  sessionStorage.clear();
  window.history.pushState({}, '', '/az/aynur-nails');
});

const view = (l: Lang = 'az') =>
  render(
    <NextIntlClientProvider locale={l} messages={texts[l]}>
      <BookingFlow master={master} />
    </NextIntlClientProvider>,
  );
const ribbon = (l: Lang = 'az') =>
  screen.getByRole('listbox', { name: texts[l].steps.choose_time });
const tile = (n: number) => ribbon().children[n] as HTMLButtonElement;
/** The part that scrolls; the tiles stand in a grid inside it (TECH-142). */
const scroller = () => ribbon().parentElement!;
const chosen = (l: Lang = 'az') =>
  within(ribbon(l)).getByRole('option', { selected: true }).getAttribute('aria-label');

async function toForm(day: number, time: string) {
  await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
  await screen.findAllByRole('option', { name: /^\d\d:\d\d$/ });
  await userEvent.click(tile(day));
  await userEvent.click(await screen.findByRole('option', { name: time }));
  await userEvent.click(screen.getByRole('button', { name: 'Davam et' }));
  await screen.findByText('Məlumatlarınız');
}
async function send() {
  await userEvent.type(screen.getByLabelText('Adınız'), 'Leyla');
  await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '559998877');
  await userEvent.click(screen.getByRole('checkbox'));
  await userEvent.click(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }));
}

describe('the chosen day survives', () => {
  it('«time is taken»: the same day, without the time', async () => {
    free = { 0: ['12:00'], 18: ['10:00', '11:00'] };
    createBooking.mockImplementation(async () => {
      free[18] = ['11:00'];
      throw new ApiError(409, 'SLOT_UNAVAILABLE');
    });
    view();
    await toForm(18, '10:00');
    await send();
    await screen.findByText(az.time.slot_taken);
    expect(await screen.findByRole('option', { name: '11:00' })).toBeInTheDocument();
    expect(chosen()).toBe(label(18));
    expect(screen.queryByRole('option', { name: '10:00' })).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
  });

  it('it was the last time of the day: says so and offers the nearest free day', async () => {
    free = { 10: ['10:00'], 25: ['09:00'] };
    createBooking.mockImplementation(async () => {
      free[10] = [];
      throw new ApiError(409, 'SLOT_UNAVAILABLE');
    });
    view();
    await toForm(10, '10:00');
    await send();
    const next = await screen.findByRole('button', { name: `Ən yaxın boş gün: ${label(25)}` });
    expect(screen.getByText('Bu tarix üçün boş vaxt yoxdur')).toBeInTheDocument();
    expect(chosen()).toContain(label(10));

    await userEvent.click(next);
    expect(chosen()).toBe(label(25));
    expect(tile(25)).toHaveFocus();
    expect(screen.getByRole('option', { name: '09:00' })).toBeInTheDocument();
  });

  it('a language switch before a time is picked', async () => {
    free = { 0: ['12:00'], 4: ['13:00'], 12: ['14:00'] };
    const first = view();
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await screen.findByRole('option', { name: '12:00' });
    await userEvent.click(tile(12));
    await screen.findByRole('option', { name: '14:00' });
    first.unmount();
    view('ru');
    expect(await screen.findByRole('option', { name: '14:00' })).toBeInTheDocument();
    expect(chosen('ru')).toBe(label(12, 'ru'));
  });

  it('Back from the form: the ribbon is scrolled to the day of the time', async () => {
    free = { 0: ['12:00'], 3: ['15:00'], 18: ['10:00'] };
    // jsdom has no layout: 60 px tiles with an 8 px gap in a 393 px window.
    const rect = jest
      .spyOn(HTMLElement.prototype, 'getBoundingClientRect')
      .mockImplementation(function (this: HTMLElement) {
        const row = this.parentElement?.getAttribute('role') === 'listbox' && this.parentElement;
        const left = row ? 20 + [...row.children].indexOf(this) * 68 - row.parentElement!.scrollLeft : 0;
        const width = row ? 60 : 393;
        return { left, width, right: left + width } as DOMRect;
      });
    try {
      view();
      await toForm(18, '10:00');
      await act(async () => {
        window.history.back();
        await new Promise((r) => setTimeout(r, 50));
      });
      await screen.findByText('Vaxt seçin');
      expect(chosen()).toBe(label(18));
      const { left, right } = tile(18).getBoundingClientRect();
      expect(scroller().scrollLeft).toBeGreaterThan(0);
      expect(left).toBeGreaterThanOrEqual(0);
      expect(right).toBeLessThanOrEqual(393);
    } finally {
      rect.mockRestore();
    }
  });
});

describe('a damaged saved choice is dropped (Leyla L-1)', () => {
  const slot = { startsAt: 'x', localTime: '10:00' };
  const bad: [string, unknown][] = [
    ['garbage text', 'zzz'],
    ['garbage that starts like a date', `${date(3)}zzz`],
    ['no such calendar day', `${today.slice(0, 8)}99`],
    ['a past date', date(-1)],
    ['a date beyond the window', date(31)],
    ['a number', 99999999],
    ['an object', { a: 1 }],
    ['an array', [date(3)]],
  ];
  const open = async (saved: object) => {
    free = { 0: ['12:00'], 3: ['10:00'] };
    sessionStorage.setItem('sheasy:booking:aynur-nails', JSON.stringify({ serviceId: 's1', ...saved }));
    window.history.replaceState({}, '', '/az/aynur-nails?step=3');
    view();
    expect(await screen.findByRole('option', { name: '12:00' })).toBeInTheDocument();
    expect(chosen()).toBe(label(0));
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeDisabled();
    expect(fetchSlots).toHaveBeenCalledTimes(1);
  };

  it.each(bad)('day: %s', (_l, day) => open({ day }));
  it.each(bad)('slot date: %s', (_l, slotDate) => open({ slot, slotDate }));
  it('a slot of a wrong type', () => open({ slot: { startsAt: 'x', localTime: {} }, slotDate: date(3) }));

  it('a damaged day with a valid time: the day of that time', async () => {
    free = { 0: ['12:00'], 12: ['10:00'] };
    sessionStorage.setItem(
      'sheasy:booking:aynur-nails',
      JSON.stringify({
        serviceId: 's1',
        day: 'zzz',
        slot: { startsAt: `${date(12)}T10:00`, localTime: '10:00' },
        slotDate: date(12),
      }),
    );
    window.history.replaceState({}, '', '/az/aynur-nails?step=2');
    view();
    expect(await screen.findByRole('option', { name: '10:00' })).toHaveAttribute('aria-selected', 'true');
    expect(chosen()).toBe(label(12));
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeEnabled();
  });

  it('the last day of the window is kept', async () => {
    free = { 0: ['12:00'], 30: ['09:00'] };
    sessionStorage.setItem('sheasy:booking:aynur-nails', JSON.stringify({ serviceId: 's1', day: date(30) }));
    window.history.replaceState({}, '', '/az/aynur-nails?step=2');
    view();
    expect(await screen.findByRole('option', { name: '09:00' })).toBeInTheDocument();
    expect(chosen()).toBe(label(30));
  });
});

describe('a day without free time', () => {
  const scrollToSecondWeek = () => {
    const size = { scrollWidth: 2140, clientWidth: 393, scrollLeft: 300 };
    for (const [k, value] of Object.entries(size)) {
      Object.defineProperty(scroller(), k, { value, configurable: true });
    }
    fireEvent.scroll(scroller());
  };
  const openDay = (n: number, l: Lang = 'az') => {
    sessionStorage.setItem('sheasy:booking:aynur-nails', JSON.stringify({ serviceId: 's1', day: date(n) }));
    window.history.replaceState({}, '', '/az/aynur-nails?step=2');
    view(l);
  };
  const offer = (n: number) => `Ən yaxın boş gün: ${label(n)}`;

  // [chosen, free days, offered, requests of up to 7 days]
  it.each([
    [10, [9, 25], 9, 3],
    [10, [8, 12], 12, 3],
    [10, [11], 11, 2],
    [10, [25], 25, 5],
    [28, [3], 3, 5],
  ])('chosen %i, free %j → the nearest is %i', async (chosenDay, days, nearest, requests) => {
    free = Object.fromEntries(days.map((d) => [d, ['12:00']]));
    openDay(chosenDay);
    expect(await screen.findByRole('button', { name: offer(nearest) })).toBeInTheDocument();
    expect(chosen()).toContain(label(chosenDay));
    await act(() => new Promise((r) => setTimeout(r, 30)));
    expect(fetchSlots).toHaveBeenCalledTimes(requests);
  });

  it('nothing later: offers the last free day before it', async () => {
    free = { 0: ['12:00'], 2: ['13:00'] };
    openDay(20);
    expect(await screen.findByRole('button', { name: offer(2) })).toBeInTheDocument();
  });

  it.each([
    ['az', 'Ən yaxın boş gün: '],
    ['ru', 'Ближайший свободный день: '],
    ['en', 'Nearest free day: '],
  ] as const)('%s: the date is on its own line, the name is one phrase', async (l, text) => {
    free = { 11: ['12:00'] };
    openDay(10, l);
    const button = await screen.findByRole('button', { name: text + label(11, l) });
    const day = within(button).getByText(label(11, l), { collapseWhitespace: false });
    expect(day).toHaveClass('block');
    expect(button.firstChild).toHaveTextContent(text.trim());
    expect(button.lastChild).toBe(day);
  });

  it('waits for the days in between before it offers one', async () => {
    free = { 9: ['12:00'], 12: ['12:00'] };
    const answer = fetchSlots.getMockImplementation()!;
    let release = () => {};
    const gate = new Promise<void>((r) => (release = r));
    fetchSlots.mockImplementation(async (...a: string[]) => {
      if (a[2] <= date(9) && a[3] >= date(9)) await gate;
      return answer(...a);
    });
    openDay(10);
    expect(await screen.findByText('Bu tarix üçün boş vaxt yoxdur')).toBeInTheDocument();
    await waitFor(() => expect(fetchSlots).toHaveBeenCalledTimes(3));
    // The 12th is known to be free, the 9th is not known yet.
    expect(screen.queryByRole('button', { name: /Ən yaxın/ })).not.toBeInTheDocument();
    release();
    expect(await screen.findByRole('button', { name: offer(9) })).toBeInTheDocument();
  });

  it('nothing free in the window: only the text', async () => {
    free = {};
    openDay(10);
    expect(await screen.findByText(az.time.no_slots_horizon)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /Ən yaxın/ })).not.toBeInTheDocument();
  });

  it('«Bağlı» on the selected tile is readable in both themes', async () => {
    free = { 0: ['12:00'] };
    view();
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await screen.findByRole('option', { name: '12:00' });
    await userEvent.click(tile(9));
    const closed = await within(tile(9)).findByText('Bağlı');
    expect(closed).not.toHaveClass('text-secondary');
    expect(tile(9)).toHaveClass('bg-accent-fill', 'text-on-accent');

    const css = readFileSync('src/app/globals.css', 'utf8');
    const luminance = (hex: string) =>
      [1, 3, 5]
        .map((i) => parseInt(hex.slice(i, i + 2), 16) / 255)
        .map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4))
        .reduce((sum, c, i) => sum + c * [0.2126, 0.7152, 0.0722][i], 0);
    const values = (name: string) =>
      [...css.matchAll(new RegExp(`--${name}: (#\\w{6});`, 'g'))].map((m) => luminance(m[1]));
    const text = values('text-onAccent');
    const fill = values('accent-fill');
    expect(text).toHaveLength(2); // light, dark
    text.forEach((l, i) => expect((l + 0.05) / (fill[i] + 0.05)).toBeGreaterThanOrEqual(4.5));
  });

  it('scrolling the ribbon loads the next week, closed days look closed before a tap', async () => {
    free = { 0: ['12:00'], 8: ['12:00'] };
    view();
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await screen.findByRole('option', { name: '12:00' });
    expect(fetchSlots).toHaveBeenCalledTimes(1);
    expect(within(tile(9)).queryByText('Bağlı')).not.toBeInTheDocument();

    scrollToSecondWeek();
    expect(await within(tile(9)).findByText('Bağlı')).toBeInTheDocument();
    expect(within(tile(8)).queryByText('Bağlı')).not.toBeInTheDocument();
    expect(fetchSlots).toHaveBeenCalledTimes(2);
    expect(chosen()).toBe(label(0));
  });

  it('the next week fails: an error with a retry, the loaded times stay usable', async () => {
    free = { 0: ['12:00'] };
    view();
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    await screen.findByRole('option', { name: '12:00' });
    fetchSlots.mockRejectedValueOnce(new TypeError('Failed to fetch'));
    scrollToSecondWeek();
    expect(await screen.findByText(az.errors.error_generic)).toBeInTheDocument();
    await userEvent.click(screen.getByRole('option', { name: '12:00' }));
    expect(chosen()).toBe(label(0));
    expect(screen.getByRole('button', { name: 'Davam et' })).toBeEnabled();
    expect(fetchSlots).toHaveBeenCalledTimes(2); // no request loop

    await userEvent.click(screen.getByRole('button', { name: az.form.retry }));
    expect(await within(tile(9)).findByText('Bağlı')).toBeInTheDocument();
    expect(screen.queryByText(az.errors.error_generic)).not.toBeInTheDocument();
    expect(screen.getByRole('option', { name: '12:00' })).toHaveAttribute('aria-selected', 'true');
  });
});

it('while sending the language is locked; the confirmation shows the number, nothing stores it', async () => {
  free = { 0: ['12:00'] };
  let answer: (v: unknown) => void = () => {};
  createBooking.mockReturnValue(new Promise((r) => (answer = r)));
  view();
  await toForm(0, '12:00');
  expect(screen.getByRole('button', { name: 'ru' })).toBeEnabled();
  await send();
  for (const l of ['az', 'ru', 'en']) expect(screen.getByRole('button', { name: l })).toBeDisabled();

  answer({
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
  });
  expect(await screen.findByText('55 999-88-77')).toBeInTheDocument();
  await waitFor(() =>
    expect(
      JSON.stringify([{ ...sessionStorage }, { ...localStorage }, document.cookie, window.location.href]),
    ).not.toMatch(/9998877|999-88/),
  );
});
