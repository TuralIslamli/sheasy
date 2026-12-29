'use client';

import { useLocale, useTranslations } from 'next-intl';
import { usePathname, useRouter } from 'next/navigation';
import { locales, localeCookie, type Locale } from '@/i18n/config';

/** AZ / RU / EN switch. Persists choice in NEXT_LOCALE cookie and swaps the
 *  locale segment of the current path. Each button is a 44×44 touch target. */
export function LocaleSwitch({ disabled = false }: { disabled?: boolean }) {
  const current = useLocale();
  const pathname = usePathname();
  const router = useRouter();
  const t = useTranslations('common');

  const switchTo = (locale: Locale) => {
    if (locale === current) return;
    document.cookie = `${localeCookie}=${locale}; path=/; max-age=31536000; samesite=lax`;
    const segments = pathname.split('/');
    segments[1] = locale; // replace locale segment
    // Keep `?step=` so the client stays on the same booking step (TECH-39).
    router.replace(segments.join('/') + window.location.search);
  };

  return (
    <div
      role="group"
      aria-label={t('language')}
      className="flex rounded-md bg-surface-raised"
    >
      {locales.map((locale) => {
        const active = locale === current;
        return (
          <button
            key={locale}
            type="button"
            lang={locale}
            aria-pressed={active}
            disabled={disabled}
            onClick={() => switchTo(locale)}
            className={`min-h-touch min-w-touch rounded-md text-center text-xs font-semibold uppercase disabled:opacity-50 ${
              active ? 'bg-accent-fill text-on-accent' : 'text-primary'
            }`}
          >
            {locale}
          </button>
        );
      })}
    </div>
  );
}
