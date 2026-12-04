import type { ReactElement, ReactNode } from 'react';
import { render, type RenderOptions } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import az from '../../messages/az.json';

export function renderWithIntl(
  ui: ReactElement,
  options?: Omit<RenderOptions, 'wrapper'>,
) {
  const wrapper = ({ children }: { children: ReactNode }) => (
    <NextIntlClientProvider locale="az" messages={az}>
      {children}
    </NextIntlClientProvider>
  );
  return render(ui, { wrapper, ...options });
}
