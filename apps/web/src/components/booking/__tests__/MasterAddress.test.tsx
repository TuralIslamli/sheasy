import { screen } from '@testing-library/react';
import { renderWithIntl } from '@/test-utils/render';
import type { PublicBookingConfirmation } from '@/lib/types';
import { MasterAddress } from '../MasterAddress';
import { Confirmation } from '../Confirmation';

const SHORT = 'Nümunə küç. 12, «Çinar» kafesinin yanı';
// 200 characters, the text of the prototype.
const LONG =
  'Nümunə rayonu, Çinar yaşayış massivi, Nümunə küçəsi 12A, 3-cü blok, 4-cü mərtəbə, mənzil 58. Giriş həyət tərəfdən, «Lalə» gül dükanının yanındakı ağ qapı, domofon 58, avtobus dayanacağından 200 m sağa';
const NO_SPACES = 'A'.repeat(200);

const booking = (address?: string | null): PublicBookingConfirmation => ({
  bookingId: 'b1',
  status: 'confirmed',
  master: { displayName: 'Aynur', phoneNumber: '+994501234567', address },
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

// jsdom has no layout: line count and page width are checked in a browser.
function expectAddress(address: string) {
  const text = screen.getByText(address, { selector: 'bdi' });
  expect(text.parentElement).toHaveClass('[overflow-wrap:anywhere]');
  expect(text.parentElement).not.toHaveClass('truncate');
  const link = screen.getByRole('link', { name: 'Xəritədə aç' });
  expect(link).toHaveAccessibleDescription(address);
  expect(link).toHaveAttribute('target', '_blank');
  expect(link).toHaveAttribute('rel', 'noopener noreferrer');
  expect(link).toHaveClass('min-h-touch');
}

describe('step 1 address (FB-11)', () => {
  it.each([
    ['page_short', SHORT],
    ['page_long', LONG],
    ['200 characters without spaces', NO_SPACES],
  ])('%s', (_state, address) => {
    renderWithIntl(<MasterAddress address={address} />);
    expectAddress(address);
    // Google honours it on div, span and section only.
    const box = screen.getByText(address).closest('div[data-nosnippet]');
    expect(box).toContainElement(screen.getByRole('link'));
  });

  it.each([['null', null], ['a missing field', undefined]])(
    'page_none: %s renders nothing',
    (_l, address) => {
      const { container } = renderWithIntl(<MasterAddress address={address} />);
      expect(container).toBeEmptyDOMElement();
    },
  );
});

describe('confirmation address (FB-11)', () => {
  it.each([
    ['conf_short', SHORT],
    ['conf_long', LONG],
  ])('%s: own card before the phone', (_state, address) => {
    renderWithIntl(<Confirmation clientPhone="+994559998877" data={booking(address)} />);
    expectAddress(address);
    const label = screen.getByText('Ünvan');
    const after = (a: Element, b: Element) =>
      a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING;
    expect(after(screen.getByText('Qiymət'), label)).toBeTruthy();
    expect(after(label, screen.getByText('Ustanın nömrəsi'))).toBeTruthy();
  });

  it.each([['null', null], ['a missing field', undefined]])(
    'conf_none: %s leaves no card and no gap',
    (_l, address) => {
      renderWithIntl(<Confirmation clientPhone="+994559998877" data={booking(address)} />);
      expect(screen.queryByText('Ünvan')).not.toBeInTheDocument();
      expect(screen.queryByRole('link', { name: 'Xəritədə aç' })).not.toBeInTheDocument();
      expect(document.querySelector('dl')?.nextElementSibling).toHaveTextContent(
        'Ustanın nömrəsi',
      );
    },
  );
});

it('encodes the whole address in the map link', () => {
  const address = 'Əliyev küç. 5 & 7, #3, ул. Низами +1?a=b';
  renderWithIntl(<MasterAddress address={address} />);
  const href = screen.getByRole('link').getAttribute('href')!;
  expect(href).toBe(
    'https://www.google.com/maps/search/?api=1&query=' +
      '%C6%8Fliyev%20k%C3%BC%C3%A7.%205%20%26%207%2C%20%233%2C%20' +
      '%D1%83%D0%BB.%20%D0%9D%D0%B8%D0%B7%D0%B0%D0%BC%D0%B8%20%2B1%3Fa%3Db',
  );
  expect(new URL(href).searchParams.get('query')).toBe(address);
});

it('shows markup in the address as text', () => {
  const address = '<script>alert(1)</script> küç. 1';
  const { container } = renderWithIntl(<MasterAddress address={address} />);
  expect(screen.getByText(address)).toBeInTheDocument();
  expect(container.querySelector('script')).toBeNull();
});
