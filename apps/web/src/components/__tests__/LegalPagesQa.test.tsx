import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fireEvent, render, screen } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import { locales } from '@/i18n/config';
import { LEGAL_DOCS, parseLegal, readLegal } from '@/lib/legal';
import { LocaleSwitch } from '../LocaleSwitch';
import { LegalDocumentView } from '../LegalDocumentView';
import az from '../../../messages/az.json';
import ru from '../../../messages/ru.json';
import en from '../../../messages/en.json';

// WEB-01 QA gaps: content-file guards, language switch keeps the doc, 404 and metadata, a11y.

const replace = jest.fn();
let pathname = '/az/legal/terms';
jest.mock('next/navigation', () => ({
  usePathname: () => pathname,
  useParams: () => ({ locale: pathname.split('/')[1] }),
  useRouter: () => ({ replace, push: jest.fn() }),
  notFound: () => {
    throw new Error('NEXT_NOT_FOUND');
  },
}));
jest.mock('next-intl/server', () => ({
  setRequestLocale: jest.fn(),
  getTranslations: async (arg: 'notFound' | { locale: 'az' | 'ru' | 'en' }) => {
    // The 404 metadata passes no locale: next-intl takes it from the request.
    if (arg === 'notFound') return (key: string) => az.notFound[key as keyof typeof az.notFound];
    const { locale } = arg;
    const m = { az, ru, en }[locale].legal as Record<string, string>;
    return { markup: (key: string) => m[key].replace(/<\/?w>/g, '') };
  },
}));

const CONTENT = join(process.cwd(), 'content', 'legal');
const MOBILE = join(process.cwd(), '..', 'mobile', 'assets', 'legal');
const file = (doc: string, l: string) => `${doc}_${l}.txt`;

describe('legal content files (FB-02 rules 1, 2, 8)', () => {
  it.each(LEGAL_DOCS)('%s: no BOM, LF only, same version and section count in all languages', (doc) => {
    const parsed = locales.map((l) => {
      const raw = readFileSync(join(CONTENT, file(doc, l)));
      // A BOM would make the first `@version` line a paragraph and drop version/draft.
      expect(raw.subarray(0, 3).equals(Buffer.from([0xef, 0xbb, 0xbf]))).toBe(false);
      expect(raw.includes(0x0d)).toBe(false);
      return readLegal(doc, l);
    });
    expect(new Set(parsed.map((p) => p.version)).size).toBe(1);
    const headings = parsed.map((p) => p.blocks.filter((b) => b.kind === 'heading').length);
    expect(new Set(headings).size).toBe(1);
  });

  // Drift guard for the shortcut in lib/legal.ts; active once FB-02 (#135) assets are on the branch.
  const mobileFiles = LEGAL_DOCS.flatMap((d) => locales.map((l) => file(d, l))).filter((f) =>
    existsSync(join(MOBILE, f)),
  );
  (mobileFiles.length ? it.each(mobileFiles) : it.skip.each(['none']))(
    '%s is byte-identical to the mobile asset',
    (f) => {
      expect(readFileSync(join(CONTENT, f)).equals(readFileSync(join(MOBILE, f)))).toBe(true);
    },
  );
});

describe('parseLegal edge cases (FB-02 rule 2)', () => {
  it('CRLF input, unknown header keys ignored, header ends at first non-@ line', () => {
    expect(parseLegal('@version 2026-12-01\r\n@lang az\r\n\r\n@status draft\r\n[company] text\r\n')).toEqual({
      version: '2026-12-01',
      draft: false,
      blocks: [
        { kind: 'paragraph', text: '@status draft' },
        { kind: 'paragraph', text: '[company] text' },
      ],
    });
  });

  it('"##" or "-" without a space are paragraphs', () => {
    expect(parseLegal('@version 2026-12-01\n##A\n-b').blocks).toEqual([
      { kind: 'paragraph', text: '##A' },
      { kind: 'paragraph', text: '-b' },
    ]);
  });
});

describe('language switch on a legal page', () => {
  beforeEach(() => replace.mockClear());

  it.each([
    ['/az/legal/terms', 'RU', '/ru/legal/terms'],
    ['/ru/legal/privacy', 'EN', '/en/legal/privacy'],
  ])('%s → %s keeps the document', (from, button, to) => {
    pathname = from;
    const locale = from.split('/')[1] as 'az' | 'ru';
    render(
      <NextIntlClientProvider locale={locale} messages={{ az, ru, en }[locale]}>
        <LocaleSwitch />
      </NextIntlClientProvider>,
    );
    fireEvent.click(screen.getByRole('button', { name: button.toLowerCase() }));
    expect(replace).toHaveBeenCalledWith(to);
  });
});

describe('legal route', () => {
  // Imported lazily so the next-intl/server mock applies.
  const route = () => require('@/app/[locale]/legal/[doc]/page');

  it.each([
    ['az', 'foo'],
    ['az', 'Privacy'],
    ['de', 'privacy'],
  ])('/%s/legal/%s → 404', async (locale, doc) => {
    await expect(route().default({ params: Promise.resolve({ locale, doc }) })).rejects.toThrow(
      'NEXT_NOT_FOUND',
    );
    await expect(route().generateMetadata({ params: Promise.resolve({ locale, doc }) })).resolves.toEqual({
      title: 'Səhifə tapılmadı — Sheasy',
    });
  });

  it('is rendered per request (CSP nonce, D-48)', () => {
    expect(route().dynamic).toBe('force-dynamic');
  });

  it.each(locales)('title and hreflang alternates in %s', async (locale) => {
    const meta = await route().generateMetadata({ params: Promise.resolve({ locale, doc: 'terms' }) });
    // no markup and no soft hyphen (TECH-160)
    const title = { az: 'İstifadə şərtləri', ru: 'Условия использования', en: 'Terms of Use' }[locale];
    expect(meta.title).toBe(`${title} — Sheasy`);
    expect(meta.alternates.canonical).toMatch(new RegExp(`/${locale}/legal/terms$`));
    expect(Object.keys(meta.alternates.languages)).toEqual(['az', 'ru', 'en']);
  });
});

describe('a11y', () => {
  it.each(LEGAL_DOCS)('%s: one h1 first, then only h2 (no skipped levels)', (doc) => {
    pathname = `/az/legal/${doc}`;
    const { container } = render(
      <NextIntlClientProvider locale="az" messages={az}>
        <LegalDocumentView doc={doc} document={readLegal(doc, 'az')} />
      </NextIntlClientProvider>,
    );
    const levels = [...container.querySelectorAll('h1,h2,h3,h4,h5,h6')].map((h) => h.tagName);
    expect(levels[0]).toBe('H1');
    expect(levels.filter((t) => t === 'H1')).toHaveLength(1);
    expect(levels.slice(1).every((t) => t === 'H2')).toBe(true);
    expect(container.querySelectorAll('main')).toHaveLength(1);
  });
});
