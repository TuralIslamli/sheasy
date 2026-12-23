import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { renderWithIntl } from '@/test-utils/render';
import BookingPage, { generateMetadata } from '../page';

jest.mock('server-only', () => ({}));
jest.mock('next-intl/server', () => ({
  getTranslations: () => Promise.resolve((k: string) => k),
  setRequestLocale: () => {},
}));
jest.mock('next/navigation', () => ({
  usePathname: () => '/az/aynur-nails',
  useParams: () => ({ locale: 'az' }),
  useRouter: () => ({ replace: jest.fn() }),
}));
jest.mock('@/components/booking/BookingFlow', () => ({}));

const TEMPORARY = 'Səhifəni açmaq alınmadı. Bir az sonra yenidən cəhd edin';
const UNAVAILABLE = 'Usta hazırda online qeyd qəbul etmir';
const props = () => ({
  params: Promise.resolve({ locale: 'az', slug: 'aynur-nails' }),
});

const realFetch = global.fetch;
const fetchMock = jest.fn();
beforeEach(() => {
  fetchMock.mockReset();
  global.fetch = fetchMock;
});
afterAll(() => {
  global.fetch = realFetch;
});

const answer = (status: number, body: unknown) => () =>
  Promise.resolve({ ok: status < 400, status, json: async () => body });
const failure = { code: 'DB_DOWN', message: 'secret detail', displayName: 'Aynur' };

describe('TECH-85: the server failed, not the master', () => {
  it.each([
    ['A-1: 500', answer(500, failure)],
    ['A-1: 503', answer(503, failure)],
    ['A-1: no answer', () => Promise.reject(new TypeError('secret detail'))],
    ['A-2: 429', answer(429, failure)],
  ])('%s: temporary text and a reload button, noindex', async (_n, impl) => {
    fetchMock.mockImplementation(impl);
    const { container } = renderWithIntl(await BookingPage(props()));

    expect(screen.getByText(TEMPORARY)).toBeInTheDocument();
    expect(screen.queryByText(UNAVAILABLE)).toBeNull();
    expect(container.innerHTML).not.toMatch(/Aynur|DB_DOWN|secret|500|503|429/);
    await expect(generateMetadata(props())).resolves.toEqual({
      title: 'Sheasy',
      robots: { index: false },
    });

    // jsdom cannot reload; it reports the attempt as "not implemented: navigation".
    const log = jest.spyOn(console, 'error').mockImplementation(() => {});
    await userEvent.click(screen.getByRole('button', { name: 'Yenidən cəhd et' }));
    expect(String(log.mock.calls[0]?.[0])).toMatch(/navigation/);
    log.mockRestore();
  });

  it('A-3: booking turned off by the master keeps the name, sectors and text', async () => {
    fetchMock.mockImplementation(
      answer(200, {
        slug: 'aynur-nails',
        displayName: 'Aynur',
        sectors: ['manicure'],
        bookingAvailable: false,
        services: [],
      }),
    );
    renderWithIntl(await BookingPage(props()));
    expect(screen.getByText('Aynur')).toBeInTheDocument();
    expect(screen.getByText('Manikür')).toBeInTheDocument();
    expect(screen.getByText(UNAVAILABLE)).toBeInTheDocument();
    expect(screen.queryByText(TEMPORARY)).toBeNull();
    expect(screen.queryByRole('button', { name: 'Yenidən cəhd et' })).toBeNull();
  });
});
