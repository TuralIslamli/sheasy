'use client';

import { Fragment, type ReactNode } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { Check, Info, Phone } from 'lucide-react';
import type { PublicBookingConfirmation } from '@/lib/types';
import type { Locale } from '@/i18n/config';
import { formatPhone, isValidE164 } from '@/lib/phone';
import { AddressCard } from './MasterAddress';
import { longWord } from './BookingForm';
import { DOT, formatDuration, formatLongDate, formatMoney } from '@/lib/format';

/** Confirmation screen. No cancel/reschedule control (D-44); shows the
 *  master's phone as a tel: link so the client can call to change. */
export function Confirmation({
  data,
  clientPhone,
}: {
  data: PublicBookingConfirmation;
  /** The number sent to the master. PII: memory only (D-118). */
  clientPhone: string;
}) {
  const t = useTranslations('confirmation');
  const locale = useLocale() as Locale;

  // <bdi>: names typed by the master may be RTL or start with digits (TECH-43).
  const rows: Array<[string, ReactNode]> = [
    [t('conf_master'), <bdi key="m" className="break-words">{data.master.displayName}</bdi>],
    [
      t('conf_service'),
      <Fragment key="s">
        <bdi className="break-words">{data.serviceName}</bdi>
        {DOT}
        <span className="whitespace-nowrap">
          {formatDuration(data.durationMinutes, locale)}
        </span>
      </Fragment>,
    ],
    [t('conf_date'), formatLongDate(data.localDate, locale)],
    [t('conf_time'), data.localTime],
    [t('conf_price'), formatMoney(data.priceAmount)],
    [t('conf_phone'), <PhoneText key="p" phone={clientPhone} />],
  ];

  const telHref = `tel:${data.master.phoneNumber.replace(/[^+\d]/g, '')}`;

  return (
    <div>
      <div className="pt-6 text-center">
        <div className="mx-auto grid h-[72px] w-[72px] place-items-center rounded-full bg-success-subtle text-success">
          <Check className="h-9 w-9" strokeWidth={2.5} aria-hidden="true" />
        </div>
        <h1 className="mt-4 text-2xl font-bold">{t.rich('confirmed', { w: longWord })}</h1>
        {data.clientName && (
          <p className="mt-1 break-words text-sm text-secondary">
            {t.rich('confirmed_sub', {
              name: data.clientName,
              bdi: (chunks) => <bdi>{chunks}</bdi>,
            })}
          </p>
        )}
      </div>

      <dl className="mt-6 rounded-lg border border-border-default bg-surface p-4 shadow-card">
        {rows.map(([k, v]) => (
          <div
            key={k}
            className="flex min-h-9 flex-wrap items-center justify-between gap-x-3"
          >
            <dt className="text-sm text-secondary">{k}</dt>
            {/* A hidden line one digit longer than a phone number (a wide 0, not 1: «Vaxt» at 430 px): with less room beside the
                label the value goes under it, in every row alike. */}
            <dd className="min-w-0 flex-[1_1_min-content] text-right text-sm font-semibold before:invisible before:block before:h-0 before:overflow-hidden before:whitespace-nowrap before:content-['+994_500_023-45-67']">
              {v}
            </dd>
          </div>
        ))}
      </dl>

      <AddressCard address={data.master.address} />

      <div className="mt-3 rounded-lg border border-border-default bg-surface p-4 shadow-card">
        <span className="block text-xs text-secondary">{t('master_phone')}</span>
        <div className="mt-1 flex flex-wrap items-center justify-between gap-x-3 gap-y-2">
          <span className="text-base font-semibold">
            <PhoneText phone={data.master.phoneNumber} />
          </span>
          <a
            href={telHref}
            className="inline-flex min-h-touch items-center gap-2 whitespace-nowrap rounded-md bg-accent-fill px-4 font-semibold text-on-accent"
          >
            <Phone className="h-5 w-5" aria-hidden="true" />
            {t('call')}
          </a>
        </div>
        <p className="mt-3 flex items-start gap-2 text-[13px] text-secondary">
          <Info className="mt-0.5 h-4 w-4 shrink-0" aria-hidden="true" />
          {t('call_to_change')}
        </p>
      </div>
    </div>
  );
}

/** A number of Azerbaijan wraps only after `+994`; any other is shown as received. */
function PhoneText({ phone }: { phone: string }) {
  const text = formatPhone(phone);
  if (!isValidE164(phone)) return text;
  return (
    <>
      +994 <span className="whitespace-nowrap">{text.slice(5)}</span>
    </>
  );
}
