import type { Metadata } from 'next';
import { Search } from 'lucide-react';
import { useTranslations } from 'next-intl';
import { getTranslations } from 'next-intl/server';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';

/** Neutral title: never the master's name (TECH-62). */
export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('notFound');
  return { title: `${t('not_found')} — Sheasy` };
}

export default function LocaleNotFound() {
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
      <div className="mt-6 rounded-lg border border-border-default bg-surface p-8 text-center shadow-card">
        <div className="mx-auto mb-4 grid h-16 w-16 place-items-center rounded-full bg-surface-raised text-secondary">
          <Search className="h-7 w-7" aria-hidden="true" />
        </div>
        <h1 className="text-base font-semibold">{t('notFound.not_found')}</h1>
        <p className="mt-2 text-[13px] text-secondary">
          {t('notFound.not_found_hint')}
        </p>
      </div>
      <Footer />
    </main>
  );
}
