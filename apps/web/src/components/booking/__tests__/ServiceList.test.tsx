import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { renderWithIntl } from '@/test-utils/render';
import { ServiceList } from '../ServiceList';
import type { PublicService } from '@/lib/types';

const services: PublicService[] = [
  {
    id: 's1',
    name: 'Manikür',
    durationMinutes: 45,
    priceAmount: '30.00',
    currency: 'AZN',
  },
  {
    id: 's2',
    name: 'Kirpik artırma',
    durationMinutes: 90,
    priceAmount: '70.50',
    currency: 'AZN',
  },
];

// Normalize non-breaking spaces (money/duration use U+00A0) to plain spaces.
const normWs = (s: string | null | undefined) =>
  (s ?? '').replace(/\u00A0/g, ' ');

describe('ServiceList', () => {
  it('renders each service with duration and price', () => {
    renderWithIntl(<ServiceList services={services} onSelect={() => {}} />);
    expect(screen.getByText('Manikür')).toBeInTheDocument();
    expect(screen.getByText('Kirpik artırma')).toBeInTheDocument();

    // Duration under the name, price on the right (FB-08); NBSP → space.
    const texts = Array.from(document.querySelectorAll('span')).map((el) =>
      normWs(el.textContent),
    );
    expect(texts).toContain('45 dəq');
    expect(texts).toContain('30 ₼');
    expect(texts).toContain('1 saat 30 dəq');
    expect(texts).toContain('70,50 ₼');
  });

  // ACC-W3: jsdom has no layout, so the wrapping class is checked.
  it('wraps a 60-character service name without spaces', () => {
    const name = 'B'.repeat(60);
    renderWithIntl(<ServiceList services={[{ ...services[0], name }]} onSelect={() => {}} />);
    expect(screen.getByText(name).parentElement).toHaveClass('[overflow-wrap:anywhere]');
  });

  it('calls onSelect with the tapped service', async () => {
    const onSelect = jest.fn();
    renderWithIntl(<ServiceList services={services} onSelect={onSelect} />);
    await userEvent.click(screen.getByRole('button', { name: /Manikür/ }));
    expect(onSelect).toHaveBeenCalledWith(services[0]);
  });
});
