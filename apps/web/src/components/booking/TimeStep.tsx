'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { Globe } from 'lucide-react';
import type { PublicService, PublicSlot, PublicSlotsDay } from '@/lib/types';
import { fetchSlots } from '@/lib/api-client';
import {
  formatDuration,
  formatLongDate,
  formatMonthRange,
  formatMoney,
  formatWeekday,
  dayOfMonth,
} from '@/lib/format';
import type { Locale } from '@/i18n/config';
import { addDays, daysBetween, deviceNotInBaku, todayInBaku } from './dates';

const HORIZON_DAYS = 30;
const WINDOW = 7;

interface Props {
  slug: string;
  service: PublicService;
  /** Signals the parent to go back to step 1. */
  onChangeService: () => void;
  onSelectSlot: (slot: PublicSlot, date: string) => void;
  /** Bump this to force a slots refetch (e.g. after SLOT_UNAVAILABLE). */
  refreshToken?: number;
}

export function TimeStep({
  slug,
  service,
  onChangeService,
  onSelectSlot,
  refreshToken = 0,
}: Props) {
  const t = useTranslations();
  const locale = useLocale() as Locale;

  const today = useMemo(() => todayInBaku(), []);
  const horizonEnd = useMemo(() => addDays(today, HORIZON_DAYS), [today]);
  const showTz = useMemo(() => deviceNotInBaku(), []);

  // Map of date → slots; undefined = not yet loaded.
  const [slotsByDate, setSlotsByDate] = useState<Record<string, PublicSlot[]>>({});
  const [loadedThrough, setLoadedThrough] = useState<string | null>(null);
  const [selectedDate, setSelectedDate] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(false);
  const loadingRef = useRef(false);

  const allDates = useMemo(() => {
    const out: string[] = [];
    for (let i = 0; i <= HORIZON_DAYS; i += 1) out.push(addDays(today, i));
    return out;
  }, [today]);

  const loadWindow = useCallback(
    async (from: string) => {
      if (loadingRef.current) return;
      loadingRef.current = true;
      setLoading(true);
      setError(false);
      const to = addDays(from, WINDOW - 1);
      const cappedTo = daysBetween(to, horizonEnd) < 0 ? horizonEnd : to;
      try {
        const res = await fetchSlots(slug, service.id, from, cappedTo);
        setSlotsByDate((prev) => {
          const next = { ...prev };
          for (const day of res.days as PublicSlotsDay[]) {
            next[day.date] = day.slots;
          }
          return next;
        });
        setLoadedThrough(cappedTo);
      } catch {
        setError(true);
      } finally {
        loadingRef.current = false;
        setLoading(false);
      }
    },
    [slug, service.id, horizonEnd],
  );

  // Initial / service-change / refresh load.
  useEffect(() => {
    setSlotsByDate({});
    setLoadedThrough(null);
    setSelectedDate(null);
    void loadWindow(today);
  }, [loadWindow, today, refreshToken]);

  // Once a window is loaded, auto-select the first date that has slots.
  useEffect(() => {
    if (selectedDate) return;
    const firstWithSlots = allDates.find(
      (d) => (slotsByDate[d]?.length ?? 0) > 0,
    );
    if (firstWithSlots) {
      setSelectedDate(firstWithSlots);
      return;
    }
    // No slots yet in the loaded range: load the next window if any remain.
    if (
      loadedThrough &&
      daysBetween(loadedThrough, horizonEnd) > 0 &&
      !loadingRef.current
    ) {
      void loadWindow(addDays(loadedThrough, 1));
    }
  }, [slotsByDate, allDates, selectedDate, loadedThrough, horizonEnd, loadWindow]);

  const horizonLoaded = loadedThrough === horizonEnd;
  const anySlots = allDates.some((d) => (slotsByDate[d]?.length ?? 0) > 0);
  const emptyHorizon = horizonLoaded && !anySlots && !loading;

  // When a date is tapped: ensure its window is loaded.
  const selectDate = (date: string) => {
    setSelectedDate(date);
    if (slotsByDate[date] === undefined && !loadingRef.current) {
      void loadWindow(date);
    }
  };

  const daySlots = selectedDate ? slotsByDate[selectedDate] : undefined;

  return (
    <div>
      {/* selected service summary with Change */}
      <div className="mt-2 flex min-h-[56px] items-center gap-3 rounded-lg border border-border-default bg-surface p-4 shadow-card">
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="truncate text-[15px] font-bold">{service.name}</span>
          <span className="text-[13px] text-secondary">
            {formatDuration(service.durationMinutes, locale)} ·{' '}
            {formatMoney(service.priceAmount)}
          </span>
        </span>
        <button
          type="button"
          onClick={onChangeService}
          className="inline-flex min-h-touch items-center px-3 text-accent"
        >
          {t('steps.change')}
        </button>
      </div>

      <div className="mt-5 flex items-center justify-between">
        <h2 className="text-lg font-bold">{t('steps.choose_time')}</h2>
        <span className="flex items-center gap-2">
          {showTz && (
            <span className="inline-flex items-center gap-1 rounded-full bg-surface-raised px-2 py-0.5 text-xs">
              <Globe aria-hidden="true" className="h-3 w-3" />
              {t('common.baku_time')}
            </span>
          )}
          <span className="text-xs text-secondary">
            {t('steps.counter', { step: 2 })}
          </span>
        </span>
      </div>

      {error && (
        <div
          role="alert"
          className="mt-3 flex items-center gap-3 rounded-lg border border-error bg-error-subtle p-4"
        >
          <span className="flex-1 text-[13px]">{t('errors.error_generic')}</span>
          <button
            type="button"
            onClick={() => loadWindow(today)}
            className="inline-flex min-h-touch items-center rounded-md px-4 text-accent"
          >
            {t('form.retry')}
          </button>
        </div>
      )}

      {!emptyHorizon && (
        <>
          <div className="mt-3 flex items-center justify-between">
            <span className="text-sm font-semibold">
              {formatMonthRange(today, horizonEnd, locale)}
            </span>
          </div>
          <div
            role="listbox"
            aria-label={t('steps.choose_time')}
            className="-mx-5 mt-2 flex gap-1.5 overflow-x-auto px-5"
          >
            {allDates.map((date, i) => {
              const loaded = slotsByDate[date] !== undefined;
              const hasSlots = (slotsByDate[date]?.length ?? 0) > 0;
              const disabled = loaded && !hasSlots;
              const selected = date === selectedDate;
              return (
                <button
                  key={date}
                  type="button"
                  role="option"
                  aria-selected={selected}
                  disabled={disabled}
                  onClick={() => selectDate(date)}
                  aria-label={`${formatLongDate(date, locale)}${
                    disabled ? `, ${t('time.no_slots_day')}` : ''
                  }`}
                  className={`flex h-16 w-12 shrink-0 flex-col items-center justify-center rounded-md border ${
                    selected
                      ? 'border-accent-fill bg-accent-fill text-on-accent'
                      : disabled
                        ? 'border-border-default bg-transparent text-tertiary'
                        : 'border-border-default bg-surface text-primary'
                  }`}
                >
                  <span className="text-[11px]">
                    {i === 0
                      ? t('time.today_short')
                      : formatWeekday(date, locale)}
                  </span>
                  <span
                    className={`text-[15px] font-bold ${disabled ? 'line-through' : ''}`}
                  >
                    {dayOfMonth(date)}
                  </span>
                </button>
              );
            })}
          </div>

          {selectedDate && (
            <h3 className="mt-5 text-sm font-semibold">
              {formatLongDate(selectedDate, locale)}
            </h3>
          )}

          <SlotGrid
            loading={loading && daySlots === undefined}
            slots={daySlots}
            selectedDate={selectedDate}
            onPick={(slot) =>
              selectedDate && onSelectSlot(slot, selectedDate)
            }
          />
        </>
      )}

      {emptyHorizon && (
        <div className="mt-6 rounded-lg border border-border-default bg-surface p-5 text-center shadow-card">
          <div className="text-base font-semibold">
            {t('time.no_slots_horizon')}
          </div>
          <button
            type="button"
            onClick={onChangeService}
            className="mt-3 inline-flex min-h-touch items-center rounded-md bg-surface-raised px-4 text-sm font-semibold"
          >
            {t('time.choose_other_service')}
          </button>
        </div>
      )}
    </div>
  );
}

function SlotGrid({
  loading,
  slots,
  selectedDate,
  onPick,
}: {
  loading: boolean;
  slots: PublicSlot[] | undefined;
  selectedDate: string | null;
  onPick: (slot: PublicSlot) => void;
}) {
  const t = useTranslations('time');

  if (loading) {
    return (
      <div className="mt-3 grid grid-cols-4 gap-2" aria-hidden="true">
        {Array.from({ length: 12 }).map((_, i) => (
          <div
            key={i}
            className="h-11 animate-pulse rounded-full bg-surface-raised"
          />
        ))}
      </div>
    );
  }

  if (!selectedDate) return null;

  if (!slots || slots.length === 0) {
    return (
      <div className="mt-3 rounded-lg border border-border-default bg-surface p-5 text-center shadow-card">
        <div className="text-base font-semibold">{t('no_slots_day')}</div>
      </div>
    );
  }

  return (
    <div
      role="listbox"
      aria-label={t('no_slots_day')}
      className="mt-3 grid grid-cols-4 gap-2"
    >
      {slots.map((slot) => (
        <button
          key={slot.startsAt}
          type="button"
          role="option"
          aria-selected={false}
          onClick={() => onPick(slot)}
          className="inline-flex min-h-touch items-center justify-center rounded-full border border-border-strong bg-surface-raised text-sm font-semibold"
        >
          {slot.localTime}
        </button>
      ))}
    </div>
  );
}
