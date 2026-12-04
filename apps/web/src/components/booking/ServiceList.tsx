'use client';

import { useLocale, useTranslations } from 'next-intl';
import { ChevronRight } from 'lucide-react';
import type { PublicService } from '@/lib/types';
import { formatDuration, formatMoney } from '@/lib/format';
import type { Locale } from '@/i18n/config';

export function ServiceList({
  services,
  onSelect,
}: {
  services: PublicService[];
  onSelect: (service: PublicService) => void;
}) {
  const t = useTranslations('steps');
  const locale = useLocale() as Locale;

  return (
    <section className="mt-6">
      <div className="mb-3 flex items-center justify-between">
        <h2 className="text-lg font-bold">{t('choose_service')}</h2>
        <span className="text-xs text-secondary">{t('counter', { step: 1 })}</span>
      </div>
      <ul className="flex flex-col gap-3">
        {services.map((service) => (
          <li key={service.id}>
            <button
              type="button"
              onClick={() => onSelect(service)}
              className="flex min-h-[64px] w-full items-center gap-3 rounded-lg border border-border-default bg-surface p-4 text-left shadow-card"
            >
              <span className="flex min-w-0 flex-1 flex-col">
                <span className="truncate text-[15px] font-bold">
                  {service.name}
                </span>
                <span className="text-[13px] text-secondary">
                  {formatDuration(service.durationMinutes, locale)} ·{' '}
                  {formatMoney(service.priceAmount)}
                </span>
              </span>
              <ChevronRight
                aria-hidden="true"
                className="h-5 w-5 shrink-0 text-secondary"
              />
            </button>
          </li>
        ))}
      </ul>
    </section>
  );
}
