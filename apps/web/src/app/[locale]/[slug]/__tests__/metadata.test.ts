/** @jest-environment node */
import { generateMetadata as notFoundMetadata } from '../../not-found';
import BookingPage, { generateMetadata } from '../page';

const mockFetch = jest.fn();

jest.mock('@/lib/api-server', () => ({
  fetchPublicMaster: () => mockFetch(),
}));
jest.mock('next-intl/server', () => ({
  getTranslations: () => Promise.resolve((k: string) => k),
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

it('gives a 404 page without the master in title or Open Graph (TECH-62)', async () => {
  mockFetch.mockResolvedValue({ status: 'not_found' });
  const params = Promise.resolve({ locale: 'az', slug: 'sara' });
  await expect(generateMetadata({ params })).resolves.toEqual({
    title: 'Sheasy',
    robots: { index: false },
  });
  await expect(BookingPage({ params })).rejects.toMatchObject({
    digest: 'NEXT_NOT_FOUND',
  });
});

it('gives the 404 page a neutral title (TECH-62)', async () => {
  // getTranslations is mocked to return the key.
  await expect(notFoundMetadata()).resolves.toEqual({ title: 'not_found — Sheasy' });
});
