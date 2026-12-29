'use client';

import { AlertTriangle, CalendarOff } from 'lucide-react';
import { useTranslations } from 'next-intl';
import type { Sector } from '@/lib/types';
import { DOT } from '@/lib/format';
import { initials } from '@/lib/initials';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';
import { ctaClass } from './ActionBar';

/**
 * Shown when the master is not accepting online bookings
 * (bookingAvailable=false). No form. When a name is known it is shown with
 * sectors; otherwise only the message (Leyla note).
 * `temporary`: our server failed, the master may be accepting bookings (TECH-85).
 */
export function UnavailablePage({
  displayName,
  sectors,
  temporary = false,
}: {
  displayName?: string | null;
  sectors?: Sector[];
  temporary?: boolean;
}) {
  const t = useTranslations();
  const name = displayName ?? '';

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

      {name && (
        <div className="mt-3 flex flex-wrap items-center gap-x-4 gap-y-2">
          <span className="grid h-16 w-16 shrink-0 place-items-center rounded-full bg-accent-subtle text-[22px] font-semibold text-accent [-webkit-text-size-adjust:100%] [text-size-adjust:100%]">
            {initials(name)}
          </span>
          <span className="flex min-w-0 flex-[1_1_min-content] flex-col">
            <h1 className="break-words text-2xl font-bold">
              <bdi>{name}</bdi>
            </h1>
            {sectors && sectors.length > 0 && (
              <span className="text-sm text-secondary">
                {sectors.map((s) => t(`sectors.${s}`)).join(DOT)}
              </span>
            )}
          </span>
        </div>
      )}

      <div className="mt-6 rounded-lg border border-border-default bg-surface p-8 text-center shadow-card">
        <div className="mx-auto mb-4 grid h-16 w-16 place-items-center rounded-full bg-surface-raised text-secondary">
          {temporary ? (
            <AlertTriangle className="h-7 w-7" aria-hidden="true" />
          ) : (
            <CalendarOff className="h-7 w-7" aria-hidden="true" />
          )}
        </div>
        <p className="text-base font-semibold">
          {t(temporary ? 'errors.temporary' : 'errors.unavailable')}
        </p>
        {temporary && (
          <button
            type="button"
            onClick={() => window.location.reload()}
            className={`mt-6 ${ctaClass(false)}`}
          >
            {t('form.retry')}
          </button>
        )}
      </div>

      <Footer />
    </main>
  );
}
