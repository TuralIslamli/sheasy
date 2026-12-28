import { useLocale, useTranslations } from 'next-intl';

export function Footer() {
  const t = useTranslations('common');
  const locale = useLocale();
  return (
    <footer className="mt-8 flex flex-col items-center gap-1 pb-2">
      <span className="text-xs text-secondary">{t('powered_by')}</span>
      <a
        href={`/${locale}/legal/privacy`}
        className="inline-flex min-h-touch items-center text-center text-xs text-accent underline underline-offset-2"
      >
        {t('privacy_policy')}
      </a>
    </footer>
  );
}
