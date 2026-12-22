import { CalendarOff } from 'lucide-react';
import { useTranslations } from 'next-intl';
import type { Sector } from '@/lib/types';
import { initials } from '@/lib/initials';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';

/**
 * Shown when the master is not accepting online bookings
 * (bookingAvailable=false or a soft backend failure). No form. When a name is
 * known it is shown with sectors; otherwise only the message (Leyla note).
 */
export function UnavailablePage({
  displayName,
  sectors,
}: {
  displayName?: string | null;
  sectors?: Sector[];
}) {
  const t = useTranslations();
  const name = displayName ?? '';

  return (
    <main className="mx-auto max-w-[480px] px-5 pb-10 pt-8">
      <div className="flex min-h-[56px] items-center justify-between">
        <span
          className="font-wordmark text-xl text-accent"
          aria-label={t('common.wordmark')}
        >
          {t('common.wordmark')}
        </span>
        <LocaleSwitch />
      </div>

      {name && (
        <div className="mt-3 flex items-center gap-4">
          <span className="grid h-16 w-16 shrink-0 place-items-center rounded-full bg-accent-subtle text-[22px] font-semibold text-accent">
            {initials(name)}
          </span>
          <span className="flex min-w-0 flex-col">
            <h1 className="text-2xl font-bold">
              <bdi>{name}</bdi>
            </h1>
            {sectors && sectors.length > 0 && (
              <span className="text-sm text-secondary">
                {sectors.map((s) => t(`sectors.${s}`)).join(' · ')}
              </span>
            )}
          </span>
        </div>
      )}

      <div className="mt-6 rounded-lg border border-border-default bg-surface p-8 text-center shadow-card">
        <div className="mx-auto mb-4 grid h-16 w-16 place-items-center rounded-full bg-surface-raised text-secondary">
          <CalendarOff className="h-7 w-7" aria-hidden="true" />
        </div>
        <p className="text-base font-semibold">{t('errors.unavailable')}</p>
      </div>

      <Footer />
    </main>
  );
}
