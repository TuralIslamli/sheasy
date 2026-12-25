/** @jest-environment node */
import { generateMetadata as notFoundMetadata } from '../../not-found';
import BookingPage, { generateMetadata } from '../page';

const mockFetch = jest.fn();
let mockRequestLocale: 'az' | 'ru' | 'en' = 'az';

jest.mock('@/lib/api-server', () => ({
  fetchPublicMaster: () => mockFetch(),
}));
jest.mock('next-intl/server', () => ({
  // Without a locale next-intl takes it from the request (middleware header).
  getTranslations: (arg: unknown) =>
    Promise.resolve((k: string) =>
      arg === 'notFound'
        ? jest.requireActual(`../../../../../messages/${mockRequestLocale}.json`).notFound[k]
        : k,
    ),
  setRequestLocale: () => {},
}));
jest.mock('@/components/booking/BookingFlow', () => ({}));
jest.mock('@/components/booking/UnavailablePage', () => ({}));

it('isolates the master name in <title> and og:title with FSI/PDI (TECH-45)', async () => {
  mockFetch.mockResolvedValue({
    status: 'ok',
    master: {
      slug: 'sara',
      displayName: 'سارا',
      sectors: ['manicure'],
      timezone: 'Asia/Baku',
      bookingAvailable: true,
      captchaRequired: false,
      services: [],
    },
  });
  const meta = await generateMetadata({
    params: Promise.resolve({ locale: 'az', slug: 'sara' }),
  });
  expect(meta.title).toBe('\u2068سارا\u2069 — Sheasy');
  expect(meta.openGraph?.title).toBe('\u2068سارا\u2069 — Sheasy');
});

it('keeps the master address out of all metadata (FB-11)', async () => {
  mockFetch.mockResolvedValue({
    status: 'ok',
    master: {
      slug: 'sara',
      displayName: 'Sara',
      address: 'Nümunə küç. 12',
      sectors: ['manicure'],
      timezone: 'Asia/Baku',
      bookingAvailable: true,
      captchaRequired: false,
      services: [],
    },
  });
  const meta = await generateMetadata({
    params: Promise.resolve({ locale: 'az', slug: 'sara' }),
  });
  expect(meta.title).toContain('Sara');
  expect(JSON.stringify(meta)).not.toContain('Nümunə');
});

// CAND3-1: the server HTML takes the title from not-found.tsx, the browser
// applies the page metadata after hydration. Both must give the same title.
it.each([
  ['az', 'Səhifə tapılmadı — Sheasy'],
  ['ru', 'Страница не найдена — Sheasy'],
  ['en', 'Page not found — Sheasy'],
] as const)(
  '404 in %s: the same neutral title before and after hydration (TECH-62, CAND3-1)',
  async (locale, title) => {
    mockRequestLocale = locale;
    mockFetch.mockResolvedValue({ status: 'not_found' });
    await expect(notFoundMetadata()).resolves.toEqual({ title });
    for (const slug of ['sara', 'legal']) {
      const params = Promise.resolve({ locale, slug });
      await expect(generateMetadata({ params })).resolves.toEqual({ title });
      await expect(BookingPage({ params })).rejects.toMatchObject({
        digest: 'NEXT_NOT_FOUND',
      });
    }
  },
);
