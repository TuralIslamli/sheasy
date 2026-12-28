import { existsSync } from 'node:fs';
import { join } from 'node:path';
import type { ReactElement } from 'react';
import { render, screen } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import { locales, isLocale, type Locale } from '@/i18n/config';
import { LEGAL_DOCS, isLegalDoc, parseLegal, readLegal } from '@/lib/legal';
import { LegalDocumentView } from '../LegalDocumentView';
import { Footer } from '../Footer';
import { BookingForm } from '../booking/BookingForm';
import az from '../../../messages/az.json';
import ru from '../../../messages/ru.json';
import en from '../../../messages/en.json';

jest.mock('next/navigation', () => ({
  usePathname: () => '/az/legal/privacy',
  useParams: () => ({ locale: 'az' }),
  useRouter: () => ({ replace: jest.fn(), push: jest.fn() }),
}));

const messages = { az, ru, en };

function renderIn(locale: Locale, ui: ReactElement) {
  return render(
    <NextIntlClientProvider locale={locale} messages={messages[locale]}>
      {ui}
    </NextIntlClientProvider>,
  );
}

const ROUTE = join(process.cwd(), 'src/app/[locale]/legal/[doc]/page.tsx');

/** A `/legal/` href resolves when it is `/{locale}/legal/{doc}` and the route exists. */
function expectResolves(href: string | null) {
  const m = href?.match(/^\/([^/]+)\/legal\/([^/?#]+)$/);
  expect(m).not.toBeNull();
  expect(isLocale(m![1])).toBe(true);
  expect(isLegalDoc(m![2])).toBe(true);
  expect(existsSync(ROUTE)).toBe(true);
}

describe('parseLegal', () => {
  it('parses header, headings, paragraphs and bullets (FB-02 AC-S6)', () => {
    expect(parseLegal('@version 2026-12-01\n@status draft\n## A\ntext\n\n- item\n@x y')).toEqual({
      version: '2026-12-01',
      draft: true,
      blocks: [
        { kind: 'heading', text: 'A' },
        { kind: 'paragraph', text: 'text' },
        { kind: 'bullet', text: 'item' },
        { kind: 'paragraph', text: '@x y' },
      ],
    });
  });
});

describe.each(locales)('legal pages in %s', (locale) => {
  it.each(LEGAL_DOCS)('renders %s with title, version and sections', (doc) => {
    const document = readLegal(doc, locale);
    expect(document.version).toBe('2026-12-01');
    renderIn(locale, <LegalDocumentView doc={doc} document={document} />);

    expect(
      screen.getByRole('heading', { level: 1, name: messages[locale].legal[doc].replace(/<\/?w>/g, '') }),
    ).toBeInTheDocument();
    expect(screen.getByText(/01\.12\.2026/)).toBeInTheDocument();
    expect(screen.getByText(messages[locale].legal.draft)).toBeInTheDocument();
    expect(screen.getAllByRole('heading', { level: 2 }).length).toBeGreaterThan(0);
  });

  it('footer and booking consent links resolve to existing legal routes', () => {
    renderIn(
      locale,
      <>
        <Footer />
        <BookingForm
          service={{ id: 's1', name: 'Manikür', durationMinutes: 45, priceAmount: '30.00', currency: 'AZN' }}
          slot={{ startsAt: '2026-12-01T08:00:00Z', localTime: '12:00' }}
          date="2026-12-01"
          captchaRequired={false}
          submitting={false}
          banner={null}
          captchaResetToken={0}
          onChangeTime={() => {}}
          onSubmit={() => {}}
        />
      </>,
    );
    const hrefs = screen
      .getAllByRole('link')
      .map((a) => a.getAttribute('href'))
      .filter((h) => h?.includes('/legal/'));
    expect(hrefs.length).toBe(2);
    hrefs.forEach((href) => {
      expect(href!.startsWith(`/${locale}/`)).toBe(true);
      expectResolves(href);
    });
  });
});
