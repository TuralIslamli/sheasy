import type { ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';
import { longWord } from '@/components/longWord';
import {
  formatLegalVersion,
  type LegalBlock,
  type LegalDoc,
  type LegalDocument,
} from '@/lib/legal';

// Plain React text nodes only: no HTML from the files is ever injected.
function renderBlocks(blocks: LegalBlock[]): ReactNode[] {
  const out: ReactNode[] = [];
  let bullets: string[] = [];
  const flush = () => {
    if (!bullets.length) return;
    out.push(
      <ul key={`ul-${out.length}`} className="mt-2 list-disc space-y-1 pl-5">
        {bullets.map((text, i) => (
          <li key={i}>{text}</li>
        ))}
      </ul>,
    );
    bullets = [];
  };
  for (const block of blocks) {
    if (block.kind === 'bullet') {
      bullets.push(block.text);
      continue;
    }
    flush();
    out.push(
      block.kind === 'heading' ? (
        <h2 key={out.length} className="mt-6 text-base font-semibold">
          {block.text}
        </h2>
      ) : (
        <p key={out.length} className="mt-2">
          {block.text}
        </p>
      ),
    );
  }
  flush();
  return out;
}

export function LegalDocumentView({
  doc,
  document,
}: {
  doc: LegalDoc;
  document: LegalDocument;
}) {
  const t = useTranslations();
  return (
    <main className="mx-auto max-w-[480px] px-5 pb-10 pt-8">
      <div className="flex min-h-[56px] items-center justify-between">
        <span
          className="font-wordmark text-xl text-accent [-webkit-text-size-adjust:100%] [text-size-adjust:100%]"
          aria-label={t('common.wordmark')}
        >
          {t('common.wordmark')}
        </span>
        <LocaleSwitch />
      </div>
      <article className="mt-6 break-words rounded-lg border border-border-default bg-surface p-5 text-sm leading-relaxed shadow-card">
        <h1 className="text-xl font-semibold">{t.rich(`legal.${doc}`, { w: longWord })}</h1>
        <p className="mt-2 flex flex-wrap items-center gap-2 text-xs text-secondary">
          {document.draft && (
            <span className="rounded-full bg-warning-subtle px-2 py-0.5 font-semibold text-warning">
              {t('legal.draft')}
            </span>
          )}
          <span>{t('legal.version', { date: formatLegalVersion(document.version) })}</span>
        </p>
        {renderBlocks(document.blocks)}
      </article>
      <Footer />
    </main>
  );
}
