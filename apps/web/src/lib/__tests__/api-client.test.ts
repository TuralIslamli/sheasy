import { ApiError, createBooking, fetchMaster, fetchSlots } from '../api-client';

// TECH-179, rules 1, 2 and 4: 20 seconds from the start to the whole answer.
const realFetch = global.fetch;
const fetchMock = jest.fn();
beforeEach(() => {
  jest.useFakeTimers();
  global.fetch = fetchMock;
});
afterEach(() => {
  jest.useRealTimers();
  global.fetch = realFetch;
});

/** Never settles by itself; rejects when aborted, as the browser does. */
const hang = (signal?: AbortSignal | null) =>
  new Promise<never>((_, reject) =>
    signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError'))),
  );
const booking = { serviceId: 's1' } as Parameters<typeof createBooking>[1];
const requests: [string, () => Promise<unknown>][] = [
  ['fetchMaster', () => fetchMaster('m')],
  ['fetchSlots', () => fetchSlots('m', 's1', '2026-12-28', '2027-01-03')],
  ['createBooking', () => createBooking('m', booking, 'key')],
];
/** What the request has come to so far. */
const watch = (p: Promise<unknown>) => {
  const seen: { state: string; error?: unknown } = { state: 'waiting' };
  p.then(
    () => (seen.state = 'answered'),
    (error) => Object.assign(seen, { state: 'failed', error }),
  );
  return seen;
};

describe.each(requests)('%s: the limit of 20 seconds', (_name, start) => {
  it.each([
    ['no answer', (s?: AbortSignal | null) => hang(s)],
    ['the body never ends', async (s?: AbortSignal | null) => ({ ok: true, json: () => hang(s) })],
    [
      'the body of a refusal never ends',
      async (s?: AbortSignal | null) => ({ ok: false, status: 409, json: () => hang(s) }),
    ],
  ])('%s: fails as a network error does', async (_l, answer) => {
    fetchMock.mockImplementation((_url, init?: RequestInit) => answer(init?.signal));
    const seen = watch(start());
    await jest.advanceTimersByTimeAsync(19_999);
    expect(seen.state).toBe('waiting');
    await jest.advanceTimersByTimeAsync(1);
    expect(seen.state).toBe('failed');
    expect(seen.error).not.toBeInstanceOf(ApiError);
  });

  it('an answer in time stops the clock', async () => {
    fetchMock.mockResolvedValue({ ok: true, json: async () => ({ a: 1 }) });
    await expect(start()).resolves.toEqual({ a: 1 });
    expect(jest.getTimerCount()).toBe(0);
  });

  it('a refusal in time keeps its code', async () => {
    fetchMock.mockResolvedValue({ ok: false, status: 404, json: async () => ({ code: 'X' }) });
    await expect(start()).rejects.toMatchObject({ httpStatus: 404, code: 'X' });
  });
});

it.each(['before', 'during'])('the caller aborts %s the request', async (when) => {
  fetchMock.mockImplementation((_url, init: RequestInit) =>
    init.signal?.aborted ? Promise.reject(new DOMException('aborted', 'AbortError')) : hang(init.signal),
  );
  const caller = new AbortController();
  if (when === 'before') caller.abort();
  const seen = watch(fetchSlots('m', 's1', '2026-12-28', '2027-01-03', caller.signal));
  caller.abort();
  await jest.advanceTimersByTimeAsync(0);
  expect(seen.state).toBe('failed');
  expect(jest.getTimerCount()).toBe(0);
});
