import { act, cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import { BookingFlow, drafts } from '../BookingFlow';
import { addDays } from '../dates';
import { formatLongDate } from '@/lib/format';
import type { PublicMaster } from '@/lib/types';
import az from '../../../../messages/az.json';
import ru from '../../../../messages/ru.json';
import en from '../../../../messages/en.json';

const texts = { az, ru, en };
type Lang = keyof typeof texts;

// TECH-179: the page with its real api-client; only `fetch` and the clock are ours.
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

const service = (id: string, name: string) => ({
  id,
  name,
  durationMinutes: 45,
  priceAmount: '30.00',
  currency: 'AZN' as const,
});
const master: PublicMaster = {
  slug: 'aynur-nails',
  displayName: 'Aynur',
  sectors: ['manicure'],
  timezone: 'Asia/Baku',
  bookingAvailable: true,
  captchaRequired: false,
  services: [service('s1', 'Manikür'), service('s2', 'Pedikür')],
};
const confirmed = {
  bookingId: 'b1',
  status: 'confirmed',
  master: { displayName: 'Aynur', phoneNumber: '+994501234567' },
  serviceName: 'Manikür',
  durationMinutes: 45,
  priceAmount: '30.00',
  currency: 'AZN',
  startsAt: '2026-12-28T10:00:00Z',
  endsAt: '2026-12-28T10:45:00Z',
  localDate: '2026-12-28',
  localTime: '14:00',
  clientName: 'Leyla',
};

type Kind = 'slots' | 'bookings' | 'master';
interface Call {
  kind: Kind;
  from: string;
  init: RequestInit;
  answer: () => void;
  refuse: (status: number, code: string) => void;
}
let calls: Call[];
/** Requests of these kinds get no answer until `answer()`. */
let held: Set<Kind>;
let offline: boolean;
let serviceKnown: boolean;
/** Free times by date. */
let free: Record<string, string[]>;
const of = (kind: Kind) => calls.filter((c) => c.kind === kind);

const realFetch = global.fetch;
beforeEach(() => {
  calls = [];
  held = new Set();
  offline = false;
  serviceKnown = true;
  drafts.clear();
  sessionStorage.clear();
  window.history.replaceState({}, '', '/az/aynur-nails');
  global.fetch = ((input: string, init: RequestInit = {}) => {
    const url = new URL(input, 'http://api.test');
    const kind = (['slots', 'bookings'] as const).find((k) => url.pathname.endsWith(k)) ?? 'master';
    const from = url.searchParams.get('from') ?? '';
    const body = () => {
      if (kind === 'bookings') return confirmed;
      if (kind === 'master') return master;
      const days = [];
      for (let d = from; d <= url.searchParams.get('to')!; d = addDays(d, 1)) {
        days.push({
          date: d,
          slots: (free[d] ?? []).map((localTime) => ({ startsAt: `${d}T${localTime}`, localTime })),
        });
      }
      return { days };
    };
    return new Promise((resolve, reject) => {
      const ok = kind !== 'slots' || serviceKnown;
      const answer = () =>
        resolve({
          ok,
          status: ok ? 200 : 404,
          json: async () => (ok ? body() : { code: 'SERVICE_NOT_FOUND' }),
        });
      const refuse = (status: number, code: string) =>
        resolve({ ok: false, status, json: async () => ({ code }) });
      calls.push({ kind, from, init, answer, refuse });
      init.signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')));
      if (offline) reject(new TypeError('Failed to fetch'));
      else if (!held.has(kind)) answer();
    });
  }) as unknown as typeof fetch;
});
afterEach(() => {
  jest.useRealTimers();
  global.fetch = realFetch;
});

const pass = (ms: number) => act(() => jest.advanceTimersByTimeAsync(ms));
/** The clock of the phone, given in Baku time. */
const clock = (baku: string) => new Date(`${baku}:00+04:00`);
const view = (l: Lang = 'az') =>
  render(
    <NextIntlClientProvider locale={l} messages={texts[l]} timeZone="Asia/Baku">
      <BookingFlow master={master} />
    </NextIntlClientProvider>,
  );
const button = (name: string | RegExp) => screen.getByRole('button', { name });
const tap = async (el: HTMLElement) => {
  fireEvent.click(el);
  await pass(0);
};
async function openTime(baku: string, l: Lang = 'az') {
  jest.useFakeTimers({ now: clock(baku) });
  view(l);
  await tap(button(/Manikür/));
}
const time = (name: string) => screen.getByRole('option', { name });
const tiles = () => within(screen.getByRole('listbox', { name: az.steps.choose_time }));
const tile = (date: string) => tiles().getByRole('option', { name: new RegExp(formatLongDate(date, 'az')) });
const chosenDay = () => tiles().getByRole('option', { selected: true });
const next = () => button(az.steps.continue);

const show = (hidden: boolean) =>
  act(async () => {
    Object.defineProperty(document, 'hidden', { configurable: true, value: hidden });
    document.dispatchEvent(new Event('visibilitychange'));
  });
/** Leaves the page and comes back `ms` later; the timers sleep, as on a phone. */
async function away(ms: number) {
  await show(true);
  jest.setSystemTime(Date.now() + ms);
  await show(false);
  await pass(0);
}
const MIN = 60_000;

async function toForm(l: Lang = 'az') {
  free = { '2026-12-28': ['14:00', '15:00'] };
  await openTime('2026-12-28T12:00', l);
  await tap(time('14:00'));
  await tap(button(texts[l].steps.continue));
}
const nameField = (l: Lang) => screen.getByLabelText<HTMLInputElement>(texts[l].form.name);
const phoneField = (l: Lang) => screen.getByLabelText<HTMLInputElement>(texts[l].form.phone);
async function send(l: Lang = 'az') {
  fireEvent.change(nameField(l), { target: { value: 'Leyla' } });
  fireEvent.change(phoneField(l), { target: { value: '559998877' } });
  fireEvent.click(screen.getByRole('checkbox'));
  await tap(button(texts[l].form.cta));
}
const key = (c: Call) => (c.init.headers as Record<string, string>)['Idempotency-Key'];

describe('a submit without an answer (179-AC1, AC2, AC5)', () => {
  it.each(['az', 'ru', 'en'] as const)('%s: after 20 seconds the form is free, with the error', async (l) => {
    await toForm(l);
    held.add('bookings');
    await send(l);
    await pass(19_999);
    expect(button(texts[l].common.back)).toBeDisabled();
    expect(screen.queryByText(texts[l].errors.error_generic)).not.toBeInTheDocument();

    await pass(1);
    expect(screen.getByText(texts[l].errors.error_generic)).toBeInTheDocument();
    expect(button(texts[l].form.retry)).toBeEnabled();
    expect(document.querySelector('[aria-busy="true"]')).toBeNull();
    expect(button(texts[l].common.back)).toBeEnabled();
    expect(button(texts[l].steps.change)).toBeEnabled();
    const languages = within(screen.getByRole('group', { name: texts[l].common.language }));
    for (const b of languages.getAllByRole('button')) expect(b).toBeEnabled();
    expect(nameField(l)).toBeEnabled();
    expect(nameField(l)).toHaveValue('Leyla');
    expect(phoneField(l)).toBeEnabled();
    expect(phoneField(l).value.replace(/\D/g, '')).toBe('559998877');
    expect(screen.getByRole('checkbox')).toBeEnabled();
    expect(screen.getByRole('checkbox')).toBeChecked();
  });

  it('the retry goes with the same key and opens the confirmation', async () => {
    await toForm();
    held.add('bookings');
    await send();
    await pass(20_000);
    held.clear();
    await tap(button(az.form.retry));
    expect(screen.getByRole('heading', { name: /təsdiqləndi/ })).toBeInTheDocument();
    expect(of('bookings')).toHaveLength(2);
    expect(key(of('bookings')[0])).toBeTruthy();
    expect(key(of('bookings')[1])).toBe(key(of('bookings')[0]));
  });

  it('an answer after 19 seconds is a usual answer', async () => {
    await toForm();
    held.add('bookings');
    await send();
    await pass(19_000);
    of('bookings')[0].answer();
    await pass(0);
    expect(screen.getByRole('heading', { name: /təsdiqləndi/ })).toBeInTheDocument();
  });

  it('an answer after the abort changes nothing', async () => {
    await toForm();
    held.add('bookings');
    await send();
    await pass(20_000);
    const before = document.body.innerHTML;
    of('bookings')[0].answer();
    await pass(5_000);
    expect(document.body.innerHTML).toBe(before);
    expect(screen.getByText(az.errors.error_generic)).toBeInTheDocument();
  });
});

describe('other requests without an answer', () => {
  it('times: the error with a retry instead of the grey bars (179-AC3)', async () => {
    free = { '2026-12-28': ['14:00'] };
    held.add('slots');
    await openTime('2026-12-28T12:00');
    await pass(19_999);
    expect(document.querySelector('.animate-pulse')).not.toBeNull();
    await pass(1);
    expect(screen.getByRole('alert')).toHaveTextContent(az.errors.error_generic);
    expect(document.querySelector('.animate-pulse')).toBeNull();
    of('slots')[0].answer(); // too late (179-AC5)
    await pass(0);
    expect(screen.queryByRole('option', { name: '14:00' })).not.toBeInTheDocument();

    held.clear();
    await tap(button(az.form.retry));
    expect(time('14:00')).toBeInTheDocument();
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('the profile: the old list without the service stays, no more waiting (179-AC4)', async () => {
    jest.useFakeTimers({ now: clock('2026-12-28T12:00') });
    sessionStorage.setItem('sheasy:booking:aynur-nails', JSON.stringify({ serviceId: 's1' }));
    window.history.replaceState({}, '', '/az/aynur-nails?step=2');
    serviceKnown = false;
    held.add('master');
    view();
    await pass(0);
    const list = () => screen.queryAllByRole('button', { name: /Manikür|Pedikür/ }).map((b) => b.textContent);
    const before = list();
    expect(before).toHaveLength(1);
    expect(screen.getByText(az.errors.service_unavailable)).toBeInTheDocument();
    await pass(20_000);
    expect(of('master')).toHaveLength(1);
    expect(of('master')[0].init.signal?.aborted).toBe(true);
    expect(list()).toEqual(before);
  });
});

describe('a return to the time step', () => {
  it('after midnight: today, tomorrow and the times are new (179-AC6)', async () => {
    free = { '2026-12-28': ['23:55'], '2026-12-29': ['10:00'] };
    await openTime('2026-12-28T23:50');
    expect(tiles().getAllByRole('option')[0]).toHaveTextContent('Bu gün28');
    const before = of('slots').length;
    await away(20 * MIN);
    const [first, second] = tiles().getAllByRole('option');
    expect(first).toHaveTextContent('Bu gün29');
    expect(second).toHaveTextContent('Sabah30');
    expect(of('slots').slice(before).map((c) => c.from)).toEqual(['2026-12-29']);
    expect(time('10:00')).toBeInTheDocument();
  });

  it('after midnight the reload does not wait for 60 seconds', async () => {
    free = { '2026-12-28': ['23:59'], '2026-12-29': ['10:00'] };
    await openTime('2026-12-28T23:59');
    await pass(50_000);
    await away(15_000);
    expect(chosenDay()).toHaveTextContent('Bu gün29');
  });

  it('the chosen time is gone: cleared, with the message (179-AC7)', async () => {
    free = { '2026-12-28': ['14:00', '15:00'] };
    await openTime('2026-12-28T12:00');
    await tap(time('14:00'));
    expect(next()).toBeEnabled();
    free['2026-12-28'] = ['15:00'];
    await away(5 * MIN);
    expect(screen.getByRole('status')).toHaveTextContent(az.time.slot_taken);
    expect(screen.queryByRole('option', { name: '14:00' })).not.toBeInTheDocument();
    expect(next()).toBeDisabled();
    await tap(time('15:00'));
    expect(next()).toBeEnabled();
  });

  it('the chosen time is still free: kept, no message (179-AC7)', async () => {
    free = { '2026-12-28': ['14:00', '15:00'] };
    await openTime('2026-12-28T12:00');
    await tap(time('14:00'));
    const before = of('slots').length;
    await away(5 * MIN);
    expect(of('slots').length).toBe(before + 1);
    expect(time('14:00')).toHaveAttribute('aria-selected', 'true');
    expect(next()).toBeEnabled();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();
  });

  it('the chosen day has passed: today, its time is cleared with the message (179-AC8)', async () => {
    free = { '2026-12-28': ['23:55'], '2026-12-30': ['10:00'] };
    await openTime('2026-12-28T23:50');
    await tap(tile('2026-12-28'));
    await tap(time('23:55'));
    await away(20 * MIN);
    expect(chosenDay()).toHaveTextContent('Bu gün29');
    expect(screen.getByRole('status')).toHaveTextContent(az.time.slot_taken);
    expect(next()).toBeDisabled();
    expect(button(/Ən yaxın boş gün/)).toBeInTheDocument();
  });

  it.each([
    ['in the first week', '2026-12-30'],
    ['after the first week', '2027-01-10'],
  ])('a later chosen day stays, %s (179-AC8)', async (_l, day) => {
    free = { '2026-12-28': ['23:55'], '2026-12-29': ['09:00'], [day]: ['10:00'] };
    await openTime('2026-12-28T23:50');
    await tap(tile(day));
    await tap(time('10:00'));
    await away(20 * MIN);
    expect(chosenDay()).toBe(tile(day));
    expect(time('10:00')).toHaveAttribute('aria-selected', 'true');
    expect(tiles().getAllByRole('option')[0]).toHaveTextContent('Bu gün29');
  });

  it('the ribbon scrolled by hand stays where it was', async () => {
    free = { '2026-12-28': ['14:00'] };
    await openTime('2026-12-28T12:00');
    // jsdom has no layout: the chosen first tile is out of view on the left.
    const row = screen.getByRole('listbox', { name: az.steps.choose_time }).parentElement!;
    const rect = jest
      .spyOn(HTMLElement.prototype, 'getBoundingClientRect')
      .mockImplementation(function (this: HTMLElement) {
        const left = this === row ? 0 : -row.scrollLeft;
        const width = this === row ? 390 : 60;
        return { left, width, right: left + width } as DOMRect;
      });
    row.scrollLeft = 900;
    const before = of('slots').length;
    await away(5 * MIN);
    expect(of('slots').length).toBeGreaterThan(before);
    expect(row.scrollLeft).toBe(900);
    rect.mockRestore();
  });

  it('restored from the history cache; both events make one request', async () => {
    free = { '2026-12-28': ['14:00'] };
    await openTime('2026-12-28T12:00');
    const before = of('slots').length;
    jest.setSystemTime(Date.now() + 5 * MIN);
    await act(async () => {
      window.dispatchEvent(new Event('pageshow'));
    });
    await show(false);
    await pass(0);
    expect(of('slots').length).toBe(before + 1);
  });

  it('a failed reload: the usual error with a retry; quick switching asks no more', async () => {
    free = { '2026-12-28': ['14:00'] };
    await openTime('2026-12-28T12:00');
    offline = true;
    const before = of('slots').length;
    await away(5 * MIN);
    expect(screen.getByRole('alert')).toHaveTextContent(az.errors.error_generic);
    await away(5_000);
    await away(5_000);
    expect(of('slots').length).toBe(before + 1);
    offline = false;
    await tap(button(az.form.retry));
    expect(time('14:00')).toBeInTheDocument();
  });

  it('a load that was in progress gives way to the new one', async () => {
    free = { '2026-12-28': ['23:55'], '2026-12-29': ['10:00'] };
    held.add('slots');
    await openTime('2026-12-28T23:59');
    held.clear();
    await away(2 * MIN);
    expect(of('slots')[0].init.signal?.aborted).toBe(true);
    of('slots')[0].answer();
    await pass(20_000);
    expect(time('10:00')).toBeInTheDocument();
    expect(chosenDay()).toHaveTextContent('Bu gün29');
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('after 30 seconds of the same day: no request; after 60: one (179-AC9, rule 6)', async () => {
    free = { '2026-12-28': ['14:00'] };
    await openTime('2026-12-28T12:00');
    const before = of('slots').length;
    await away(30_000);
    await away(29_999);
    expect(of('slots').length).toBe(before);
    await away(1);
    expect(of('slots').length).toBe(before + 1);
  });
});

describe('a return to any other step asks for nothing (179-AC9)', () => {
  const quiet = async () => {
    const before = calls.length;
    await away(24 * 60 * MIN);
    await act(async () => {
      window.dispatchEvent(new Event('pageshow'));
    });
    await pass(0);
    expect(calls.length).toBe(before);
  };
  it('services', async () => {
    jest.useFakeTimers({ now: clock('2026-12-28T12:00') });
    view();
    await quiet();
  });
  it('the form, then the confirmation', async () => {
    await toForm();
    await quiet();
    await send();
    expect(screen.getByRole('heading', { name: /təsdiqləndi/ })).toBeInTheDocument();
    await quiet();
  });
});

/** Runs what goes back. jsdom goes back on its own timer. */
const goBack = async (how: () => void) => {
  const gone = new Promise((r) => window.addEventListener('popstate', r, { once: true }));
  await act(async () => {
    how();
    jest.advanceTimersByTime(100);
    await gone;
  });
  await pass(0);
};
/** «Dəyiş» or the arrow on the form. */
const back = (name: string) => goBack(() => fireEvent.click(button(name)));
const warned = (l: Lang = 'az') => {
  expect(screen.getByRole('alert')).toHaveTextContent(texts[l].errors.maybe_booked);
  expect(screen.queryByText(texts[l].time.slot_taken)).not.toBeInTheDocument();
  expect(screen.queryByRole('option', { name: '14:00' })).not.toBeInTheDocument();
  expect(button(texts[l].steps.continue)).toBeDisabled();
};

describe('an unanswered submit, then the time step (179-AC12)', () => {
  /** The time of the submit is gone from now on, unless `left`. */
  const unanswered = async (l: Lang = 'az', left = ['15:00']) => {
    await toForm(l);
    held.add('bookings');
    await send(l);
    await pass(20_000);
    held.clear();
    free = { '2026-12-28': left };
  };
  it.each(['az', 'ru', 'en'] as const)('%s: «Change» warns until a new choice', async (l) => {
    await unanswered(l);
    await back(texts[l].steps.change);
    warned(l);
    await pass(10_000);
    warned(l);
    await tap(time('15:00'));
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(button(texts[l].steps.continue)).toBeEnabled();
  });

  it('the back arrow warns too; a return to the page keeps the warning', async () => {
    await unanswered();
    await back(az.common.back);
    warned();
    await away(5 * MIN);
    warned();
  });

  it('gone after a return to the page: the warning, not «taken»', async () => {
    await unanswered('az', ['14:00', '15:00']);
    await back(az.steps.change);
    expect(time('14:00')).toHaveAttribute('aria-selected', 'true');
    free = { '2026-12-28': ['15:00'] };
    await away(5 * MIN);
    warned();
  });

  it('a reload and a language switch: before and after the warning', async () => {
    await unanswered();
    cleanup();
    window.history.replaceState({}, '', '/az/aynur-nails?step=2');
    view();
    await pass(0);
    warned();
    cleanup();
    view('ru');
    await pass(0);
    warned('ru');
  });

  it('the warning is brought into view once, under the header', async () => {
    const scrollBy = jest.spyOn(window, 'scrollBy').mockImplementation(() => {});
    const rect = jest
      .spyOn(HTMLElement.prototype, 'getBoundingClientRect')
      .mockImplementation(function (this: HTMLElement) {
        // the page is scrolled: the warning is above the window, the header ends at 68
        const [top, bottom] = 'answer' in this.dataset ? [-300, -200] : this.tagName === 'HEADER' ? [0, 68] : [500, 600];
        return { top, bottom, left: 0, right: 0, width: 0 } as DOMRect;
      });
    try {
      await unanswered();
      scrollBy.mockClear();
      await back(az.steps.change);
      await away(5 * MIN);
      warned();
      expect(scrollBy.mock.calls).toEqual([[0, -368]]);
    } finally {
      rect.mockRestore();
      scrollBy.mockRestore();
    }
  });

  it('the time is still free: kept, no message, the retry has the same key', async () => {
    await unanswered('az', ['14:00', '15:00']);
    await back(az.steps.change);
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(time('14:00')).toHaveAttribute('aria-selected', 'true');
    await tap(next());
    await tap(button(az.form.cta));
    expect(of('bookings')).toHaveLength(2);
    expect(key(of('bookings')[1])).toBe(key(of('bookings')[0]));
  });

  it('no such submit: silent after «Change»', async () => {
    await toForm();
    free = { '2026-12-28': ['15:00'] };
    await back(az.steps.change);
    expect(time('15:00')).toBeInTheDocument();
    expect(next()).toBeDisabled();
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();
  });

  it('another time that vanished after the warning: «taken»', async () => {
    await unanswered('az', ['15:00', '16:00']);
    await back(az.steps.change);
    await tap(time('15:00'));
    free = { '2026-12-28': ['16:00'] };
    await away(5 * MIN);
    expect(screen.getByRole('status')).toHaveTextContent(az.time.slot_taken);
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('the day passed while the client was on the form: Back shows the new today', async () => {
    free = { '2026-12-28': ['23:55'], '2026-12-29': ['10:00'] };
    await openTime('2026-12-28T23:50');
    await tap(time('23:55'));
    await tap(next());
    await away(20 * MIN);
    await back(az.steps.change);
    expect(chosenDay()).toHaveTextContent('Bu gün29');
    expect(time('10:00')).toBeInTheDocument();
    expect(next()).toBeDisabled();
  });
});

describe('the form left by the browser Back while the submit runs (179-AC13)', () => {
  const sysBack = () => goBack(() => window.history.back());
  /** The submit of 14:00 runs, the client is on the time step; then its time is gone unless `left`. */
  const leave = async (left = ['15:00']) => {
    await toForm();
    held.add('bookings');
    await send();
    free = { '2026-12-28': left };
    await sysBack();
  };
  const noError = () => {
    for (const text of [az.errors.error_generic, az.errors.limit_generic, az.errors.maybe_booked]) {
      expect(screen.queryByText(text)).not.toBeInTheDocument();
    }
  };
  const step = () => new URLSearchParams(window.location.search).get('step');

  it('its time is gone: the warning at once, after the limit and after a reload', async () => {
    await leave();
    warned();
    await pass(20_000);
    warned();
    expect(screen.queryByText(az.errors.error_generic)).not.toBeInTheDocument();
    cleanup();
    view();
    await pass(0);
    warned();
  });

  it('a reload before the answer keeps the warning too', async () => {
    await leave();
    cleanup();
    view();
    await pass(0);
    warned();
  });

  it('the form of another time waits, then is free without an error and has its own key', async () => {
    await leave();
    await tap(time('15:00'));
    await tap(next());
    expect(document.querySelector('[aria-busy="true"]')).toBeDisabled();
    expect(nameField('az')).toBeDisabled();
    fireEvent.submit(document.querySelector('form')!);
    expect(of('bookings')).toHaveLength(1);

    await pass(20_000);
    noError();
    expect(screen.queryByRole('button', { name: az.form.retry })).not.toBeInTheDocument();
    expect(nameField('az')).toBeEnabled();
    held.clear();
    await tap(button(az.form.cta));
    expect(of('bookings')).toHaveLength(2);
    expect(key(of('bookings')[1])).not.toBe(key(of('bookings')[0]));
    expect(JSON.parse(of('bookings')[1].init.body as string).startsAt).toBe('2026-12-28T15:00');
  });

  it('a refusal of the second time is not mistaken for the first booking', async () => {
    await leave(['15:00', '16:00']);
    await tap(time('15:00'));
    await tap(next());
    await pass(20_000);
    await tap(button(az.form.cta));
    of('bookings')[1].refuse(409, 'SLOT_UNAVAILABLE');
    await pass(200);
    expect(step()).toBe('2');
    expect(screen.getByRole('status')).toHaveTextContent(az.time.slot_taken);
    noError();
  });

  it.each(['the time step', 'the form of another time'])('success on %s: the confirmation of 14:00', async (where) => {
    await leave();
    if (where !== 'the time step') {
      await tap(time('15:00'));
      await tap(next());
    }
    of('bookings')[0].answer();
    await pass(0);
    expect(screen.getByRole('heading', { name: /təsdiqləndi/ })).toBeInTheDocument();
    expect(screen.getByText(/14:00/)).toBeInTheDocument();
  });

  it('«taken» on the time step: stays there, new times, the message instead of the warning', async () => {
    await leave();
    warned();
    const before = of('slots').length;
    of('bookings')[0].refuse(409, 'SLOT_UNAVAILABLE');
    await pass(200);
    expect(step()).toBe('2');
    expect(screen.getByText(az.steps.choose_time)).toBeInTheDocument();
    expect(screen.getByRole('status')).toHaveTextContent(az.time.slot_taken);
    noError();
    expect(of('slots').length).toBe(before + 1);
    expect(next()).toBeDisabled();
  });

  it('«taken» on the time step does not drop another time already chosen', async () => {
    await leave();
    await tap(time('15:00'));
    of('bookings')[0].refuse(409, 'SLOT_UNAVAILABLE');
    await pass(200);
    expect(time('15:00')).toHaveAttribute('aria-selected', 'true');
    expect(next()).toBeEnabled();
  });

  it.each([
    [409, 'SLOT_UNAVAILABLE'],
    [404, 'SERVICE_NOT_FOUND'],
    [429, 'BOOKING_LIMIT_REACHED'],
    [503, 'INTERNAL_ERROR'],
  ])('%s %s on the form of another time: no error, no move', async (status, code) => {
    await leave();
    await tap(time('15:00'));
    await tap(next());
    of('bookings')[0].refuse(status, code);
    await pass(200);
    expect(step()).toBe('3');
    expect(screen.getAllByText(/15:00/).length).toBeGreaterThan(0);
    noError();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();
    expect(nameField('az')).toBeEnabled();
  });

  it('another definite refusal on the time step: the warning goes, there is no booking', async () => {
    await leave();
    of('bookings')[0].refuse(429, 'BOOKING_LIMIT_REACHED');
    await pass(200);
    expect(step()).toBe('2');
    noError();
  });

  it('two steps back, on the services: the refusal is silent', async () => {
    await leave();
    await sysBack();
    of('bookings')[0].refuse(409, 'SLOT_UNAVAILABLE');
    await pass(200);
    expect(button(/Pedikür/)).toBeInTheDocument();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();
    noError();
  });

  it('its time is still free: kept, no message, the same key after the limit', async () => {
    await leave(['14:00', '15:00']);
    expect(time('14:00')).toHaveAttribute('aria-selected', 'true');
    noError();
    await pass(20_000);
    noError();
    held.clear();
    await tap(next());
    await tap(button(az.form.cta));
    expect(key(of('bookings')[1])).toBe(key(of('bookings')[0]));
  });

  it('back on its own form before the limit: its error and the same key', async () => {
    await leave(['14:00', '15:00']);
    await tap(next());
    await pass(20_000);
    expect(screen.getByText(az.errors.error_generic)).toBeInTheDocument();
    held.clear();
    await tap(button(az.form.retry));
    expect(key(of('bookings')[1])).toBe(key(of('bookings')[0]));
  });
});
