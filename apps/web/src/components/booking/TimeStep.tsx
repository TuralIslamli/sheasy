'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { ChevronRight, Globe, Moon, Sun } from 'lucide-react';
import type { PublicService, PublicSlot, PublicSlotsDay } from '@/lib/types';
import { ApiError, fetchSlots } from '@/lib/api-client';
import {
  formatDuration,
  formatLongDate,
  formatMonthRange,
  formatMoney,
  formatWeekday,
  dayOfMonth,
} from '@/lib/format';
import type { Locale } from '@/i18n/config';
import {
  addDays,
  daysBetween,
  deviceNotInBaku,
  partOfDay,
  PARTS_OF_DAY,
  todayInBaku,
} from './dates';
import { ActionBar, ctaClass } from './ActionBar';
import { Banner } from './BookingForm';

const HORIZON_DAYS = 30;
const WINDOW = 7;

interface Props {
  slug: string;
  service: PublicService;
  /** Signals the parent to go back to step 1. */
  onChangeService: () => void;
  /** Currently highlighted slot (FB-08: a tap highlights, «Davam et» advances). */
  selectedSlot: PublicSlot | null;
  selectedSlotDate: string | null;
  /** Called when the selected slot is not in the loaded list for its day. */
  onSlotGone: () => void;
  /** Called when the API no longer knows the service. Must be stable (reload dependency). */
  onServiceGone: (serviceId: string) => void;
  onSelectSlot: (slot: PublicSlot, date: string) => void;
  onContinue: () => void;
  /** Bump this to force a slots refetch (e.g. after SLOT_UNAVAILABLE). */
  refreshToken?: number;
}

export function TimeStep({
  slug,
  service,
  onChangeService,
  selectedSlot,
  selectedSlotDate,
  onSlotGone,
  onServiceGone,
  onSelectSlot,
  onContinue,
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
  const [error, setError] = useState<'generic' | 'unavailable' | null>(null);
  const loadingRef = useRef(false);
  // A late 404 must not navigate once the client has left this step.
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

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
      setError(null);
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
      } catch (err) {
        const code = err instanceof ApiError ? err.code : undefined;
        if (code === 'SERVICE_NOT_FOUND') {
          if (mounted.current) onServiceGone(service.id);
        } else if (code === 'MASTER_NOT_FOUND' || code === 'BOOKING_UNAVAILABLE') {
          setError('unavailable');
        } else {
          setError('generic');
        }
      } finally {
        loadingRef.current = false;
        setLoading(false);
      }
    },
    [slug, service.id, horizonEnd, onServiceGone],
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
    if (selectedDate) {
      // A restored slot date (TECH-39) may lie outside the first window.
      if (slotsByDate[selectedDate] === undefined && !loading && !error) {
        void loadWindow(selectedDate);
      }
      return;
    }
    if (selectedSlotDate) {
      setSelectedDate(selectedSlotDate);
      return;
    }
    const firstWithSlots = allDates.find(
      (d) => (slotsByDate[d]?.length ?? 0) > 0,
    );
    if (firstWithSlots) {
      setSelectedDate(firstWithSlots);
      return;
    }
    // No slots yet in the loaded range: load the next window if any remain.
    if (
      !loading &&
      !error &&
      loadedThrough &&
      daysBetween(loadedThrough, horizonEnd) > 0 &&
      !loadingRef.current
    ) {
      void loadWindow(addDays(loadedThrough, 1));
    }
  }, [slotsByDate, allDates, selectedDate, selectedSlotDate, loadedThrough, horizonEnd, loadWindow, loading, error]);

  // A restored slot (TECH-39) may have passed or been taken: drop it once its
  // day is loaded, so «Davam et» is not active for a slot that is gone.
  useEffect(() => {
    const day = selectedSlotDate ? slotsByDate[selectedSlotDate] : undefined;
    if (selectedSlot && day && !day.some((s) => s.startsAt === selectedSlot.startsAt)) {
      onSlotGone();
    }
  }, [selectedSlot, selectedSlotDate, slotsByDate, onSlotGone]);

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

  const canContinue = !!selectedSlot && error !== 'unavailable';
  const daySlots = selectedDate ? slotsByDate[selectedDate] : undefined;

  return (
    <div>
      {/* selected service summary with Change */}
      <div className="mt-2 flex items-center gap-3 rounded-lg bg-surface-raised py-2 pl-4 pr-2">
        <span className="flex min-w-0 flex-1 flex-col">
          <span className="truncate text-[15px] font-semibold">
            <bdi>{service.name}</bdi>
          </span>
          {/* text-primary: secondary on surfaceRaised fails AA in light theme */}
          <span className="text-[13px] text-primary">
            {formatDuration(service.durationMinutes, locale)} ·{' '}
            {formatMoney(service.priceAmount)}
          </span>
        </span>
        <button
          type="button"
          onClick={onChangeService}
          className="press inline-flex min-h-touch items-center rounded-md px-3 text-sm font-semibold text-accent"
        >
          {t('steps.change')}
        </button>
      </div>

      <div className="mt-3 flex min-h-touch flex-wrap items-center justify-between gap-x-2 pb-2">
        <h2 className="whitespace-nowrap text-lg font-bold">{t('steps.choose_time')}</h2>
        <span className="flex flex-wrap items-center gap-x-2 gap-y-1">
          {showTz && (
            <span className="inline-flex items-center gap-1 whitespace-nowrap rounded-full bg-surface-raised px-2 py-0.5 text-xs">
              <Globe aria-hidden="true" className="h-3 w-3" />
              {t('common.baku_time')}
            </span>
          )}
          {!emptyHorizon && (
            <span className="whitespace-nowrap text-sm font-medium text-secondary">
              {formatMonthRange(today, horizonEnd, locale)}
            </span>
          )}
        </span>
      </div>

      {error === 'unavailable' && (
        <Banner icon="alert" text={t('errors.unavailable')} />
      )}

      {error === 'generic' && (
        <div
          role="alert"
          className="mt-3 flex items-center gap-3 rounded-lg border border-error bg-error-subtle p-4"
        >
          <span className="flex-1 text-[13px]">{t('errors.error_generic')}</span>
          <button
            type="button"
            onClick={() => loadWindow(today)}
            className="press inline-flex min-h-touch items-center rounded-md px-4 text-accent"
          >
            {t('form.retry')}
          </button>
        </div>
      )}

      {!emptyHorizon && error !== 'unavailable' && (
        <>
          <div
            role="listbox"
            aria-label={t('steps.choose_time')}
            className="-mx-5 flex snap-x gap-2 overflow-x-auto scroll-px-5 px-5 pb-2 pt-1 [scrollbar-width:none]"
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
                  className={`press flex h-[76px] w-[60px] shrink-0 snap-start flex-col items-center justify-center gap-0.5 rounded-lg border-[1.5px] ${
                    selected
                      ? 'border-accent-fill bg-accent-fill text-on-accent shadow-card'
                      : disabled
                        ? 'border-dashed border-border-default bg-transparent text-tertiary'
                        : 'border-border-strong bg-surface text-primary active:bg-surface-raised'
                  }`}
                >
                  <span className="text-[11px]">
                    {i === 0
                      ? t('time.today_short')
                      : i === 1
                        ? t('time.tomorrow')
                        : formatWeekday(date, locale)}
                  </span>
                  <span className="text-[17px] font-bold leading-tight">
                    {dayOfMonth(date)}
                  </span>
                  {disabled ? (
                    <span className="text-[11px] text-secondary">
                      {t('time.closed')}
                    </span>
                  ) : (
                    <span
                      aria-hidden="true"
                      className={`mt-0.5 h-1.5 w-1.5 rounded-full ${
                        !hasSlots
                          ? 'bg-transparent'
                          : selected
                            ? 'bg-on-accent'
                            : 'bg-success'
                      }`}
                    />
                  )}
                </button>
              );
            })}
          </div>

          {selectedDate && (
            <h3 className="mt-2 text-sm font-medium text-secondary">
              {formatLongDate(selectedDate, locale)}
            </h3>
          )}

          <SlotGroups
            loading={loading && daySlots === undefined}
            slots={daySlots}
            selectedDate={selectedDate}
            selectedSlot={selectedSlot}
            onPick={(slot) => selectedDate && onSelectSlot(slot, selectedDate)}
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
            className="press mt-3 inline-flex min-h-touch items-center rounded-md bg-surface-raised px-4 text-sm font-semibold"
          >
            {t('time.choose_other_service')}
          </button>
        </div>
      )}

      {!emptyHorizon && (
        <ActionBar
          summary={
            selectedSlot && selectedSlotDate
              ? `${formatLongDate(selectedSlotDate, locale)} · ${selectedSlot.localTime}`
              : undefined
          }
          price={formatMoney(service.priceAmount)}
          hint={selectedSlot || error === 'unavailable' ? undefined : t('steps.hint_pick_time')}
        >
          <button
            type="button"
            disabled={!canContinue}
            onClick={onContinue}
            className={ctaClass(!canContinue)}
          >
            {t('steps.continue')}
            {canContinue && <ChevronRight className="h-5 w-5" aria-hidden="true" />}
          </button>
        </ActionBar>
      )}
    </div>
  );
}

const GROUP_ICON = { morning: Sun, afternoon: Sun, evening: Moon } as const;

function SlotGroups({
  loading,
  slots,
  selectedDate,
  selectedSlot,
  onPick,
}: {
  loading: boolean;
  slots: PublicSlot[] | undefined;
  selectedDate: string | null;
  selectedSlot: PublicSlot | null;
  onPick: (slot: PublicSlot) => void;
}) {
  const t = useTranslations('time');

  if (loading) {
    return (
      <div aria-hidden="true">
        {PARTS_OF_DAY.map((part) => (
          <div key={part} className="mt-4">
            <div className="mb-2 h-4 w-20 animate-pulse rounded-sm bg-surface-raised" />
            <div className="flex gap-2 overflow-hidden">
              {[0, 1, 2, 3].map((i) => (
                <div
                  key={i}
                  className="h-12 w-[84px] shrink-0 animate-pulse rounded-md bg-surface-raised"
                />
              ))}
            </div>
          </div>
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
    <>
      {PARTS_OF_DAY.map((part) => {
        const group = slots.filter((s) => partOfDay(s.localTime) === part);
        if (group.length === 0) return null;
        const Icon = GROUP_ICON[part];
        return (
          <section key={part} className="mt-4">
            <h4 className="mb-2 flex items-center gap-2 text-sm font-medium text-secondary">
              <Icon className="h-4 w-4" aria-hidden="true" />
              {t(part)}
              <span className="text-xs">· {t('slots_count', { count: group.length })}</span>
            </h4>
            <div className="relative -mx-5">
              <div
                role="listbox"
                aria-label={t(part)}
                className="flex snap-x gap-2 overflow-x-auto scroll-px-5 px-5 py-1 [scrollbar-width:none]"
              >
                {group.map((slot) => {
                  const selected = slot.startsAt === selectedSlot?.startsAt;
                  return (
                    <button
                      key={slot.startsAt}
                      type="button"
                      role="option"
                      aria-selected={selected}
                      onClick={() => onPick(slot)}
                      className={`press h-12 min-w-[84px] shrink-0 snap-start rounded-md border-[1.5px] px-3 text-[15px] font-semibold tabular-nums ${
                        selected
                          ? 'border-accent-fill bg-accent-fill text-on-accent ring-[3px] ring-accent-subtle'
                          : 'border-border-strong bg-surface active:bg-surface-raised'
                      }`}
                    >
                      {slot.localTime}
                    </button>
                  );
                })}
              </div>
              {/* edge fade hints that the row scrolls */}
              <div
                aria-hidden="true"
                className="pointer-events-none absolute inset-y-0 right-0 w-7 bg-gradient-to-r from-transparent to-screen"
              />
            </div>
          </section>
        );
      })}
    </>
  );
}
