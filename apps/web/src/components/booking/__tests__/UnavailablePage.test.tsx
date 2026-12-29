import { screen } from '@testing-library/react';
import { renderWithIntl } from '@/test-utils/render';
import { UnavailablePage } from '../UnavailablePage';

jest.mock('next/navigation', () => ({
  usePathname: () => '/az/aynur-nails',
  useParams: () => ({ locale: 'az' }),
  useRouter: () => ({ replace: jest.fn(), push: jest.fn() }),
  useSearchParams: () => new URLSearchParams(),
}));

it('isolates the master name with <bdi> (TECH-43)', () => {
  renderWithIntl(<UnavailablePage displayName="سارا 2" sectors={['manicure']} />);
  const name = screen.getByText('سارا 2');
  expect(name.tagName).toBe('BDI');
  expect(name.closest('h1')).not.toBeNull();
});
