'use client';

import { useLocale, useTranslations } from 'next-intl';
import { ChevronRight, Clock } from 'lucide-react';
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
    <section className="mt-4">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-x-3">
        <h2 className="text-lg font-bold">{t('choose_service')}</h2>
        <span className="whitespace-nowrap text-xs text-secondary">
          {t('counter', { step: 1 })}
        </span>
      </div>
      <ul className="flex flex-col gap-2.5">
        {services.map((service) => (
          <li key={service.id}>
            <button
              type="button"
              onClick={() => onSelect(service)}
              className="press group flex min-h-[76px] w-full items-center gap-3 rounded-xl border border-border-default bg-surface p-4 text-left shadow-card active:border-border-strong active:bg-surface-raised"
            >
              {/* The price goes under the name when the duration does not fit beside it. */}
              <span className="flex min-w-0 flex-1 flex-wrap items-center gap-x-3">
                <span className="flex flex-[1_1_min-content] flex-col">
                  <span className="text-[15px] font-semibold [overflow-wrap:anywhere]">
                    <bdi>{service.name}</bdi>
                  </span>
                  {/* primary while pressed: secondary on surfaceRaised fails AA in light theme */}
                  <span className="flex items-center gap-1 whitespace-nowrap text-[13px] text-secondary group-active:text-primary">
                    <Clock aria-hidden="true" className="h-3 w-3 shrink-0" />
                    {formatDuration(service.durationMinutes, locale)}
                  </span>
                </span>
                <span className="ml-auto whitespace-nowrap text-[15px] font-semibold">
                  {formatMoney(service.priceAmount)}
                </span>
              </span>
              <span
                aria-hidden="true"
                className="grid h-8 w-8 shrink-0 place-items-center rounded-full bg-accent-subtle text-accent"
              >
                <ChevronRight className="h-[18px] w-[18px]" />
              </span>
            </button>
          </li>
        ))}
      </ul>
    </section>
  );
}
