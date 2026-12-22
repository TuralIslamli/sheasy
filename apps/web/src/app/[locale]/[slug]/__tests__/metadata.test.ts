/** @jest-environment node */
import { generateMetadata } from '../page';

jest.mock('@/lib/api-server', () => ({
  fetchPublicMaster: () =>
    Promise.resolve({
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
    }),
}));
jest.mock('next-intl/server', () => ({
  getTranslations: () => Promise.resolve((k: string) => k),
  setRequestLocale: () => {},
}));
jest.mock('@/components/booking/BookingFlow', () => ({}));
jest.mock('@/components/booking/UnavailablePage', () => ({}));

it('isolates the master name in <title> and og:title with FSI/PDI (TECH-45)', async () => {
  const meta = await generateMetadata({
    params: Promise.resolve({ locale: 'az', slug: 'sara' }),
  });
  expect(meta.title).toBe('\u2068سارا\u2069 — Sheasy');
  expect(meta.openGraph?.title).toBe('\u2068سارا\u2069 — Sheasy');
});
