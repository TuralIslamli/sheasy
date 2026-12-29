'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { ChevronRight, Globe, Moon, Sun } from 'lucide-react';
import type { PublicService, PublicSlot, PublicSlotsDay } from '@/lib/types';
import { ApiError, fetchSlots } from '@/lib/api-client';
import {
  DOT,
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
  HORIZON_DAYS,
  partOfDay,
  PARTS_OF_DAY,
  todayInBaku,
} from './dates';
import { ActionBar, ctaClass } from './ActionBar';
import { Banner, bringIntoView } from './BookingForm';

const WINDOW = 7;
/** A return to the page sooner than this after a load asks for nothing. */
const FRESH_MS = 60_000;

interface Props {
  slug: string;
  service: PublicService;
  /** Signals the parent to go back to step 1. */
  onChangeService: () => void;
  /** Currently highlighted slot (FB-08: a tap highlights, «Davam et» advances). */
  selectedSlot: PublicSlot | null;
  selectedSlotDate: string | null;
  /** The day the client picked; null = the first day with free time. */
  day: string | null;
  onSelectDay: (date: string) => void;
  /** Called when the selected slot is not in the loaded list for its day;
   *  `returned`: found out after the client came back to the page. */
  onSlotGone: (returned: boolean) => void;
  /** The time that is gone may be the client's own booking: warn until a new choice. */
  maybeBooked: boolean;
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
  day,
  onSelectDay,
  onSlotGone,
  maybeBooked,
  onServiceGone,
  onSelectSlot,
  onContinue,
  refreshToken = 0,
}: Props) {
  const t = useTranslations();
  const locale = useLocale() as Locale;

  const [today, setToday] = useState(() => todayInBaku());
  // Returns to the page that reloaded the times.
  const [returns, setReturns] = useState(0);
  // The day and the moment the times are fresh for.
  const fresh = useRef({ day: today, at: Date.now() });
  const horizonEnd = useMemo(() => addDays(today, HORIZON_DAYS), [today]);
  const showTz = useMemo(() => deviceNotInBaku(), []);

  // Map of date → slots; undefined = not yet loaded.
  const [slotsByDate, setSlotsByDate] = useState<Record<string, PublicSlot[]>>({});
  // How many tiles of the ribbon the client has scrolled to.
  const [seenDays, setSeenDays] = useState(0);
  const ribbon = useRef<HTMLDivElement>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<'generic' | 'unavailable' | null>(null);
  // The load in progress. Aborted by a reload and on leaving the step: a late
  // answer (a 404 navigates) must change nothing.
  const loadRef = useRef<AbortController | null>(null);

  const allDates = useMemo(() => {
    const out: string[] = [];
    for (let i = 0; i <= HORIZON_DAYS; i += 1) out.push(addDays(today, i));
    return out;
  }, [today]);

  const loadWindow = useCallback(
    async (from: string) => {
      if (loadRef.current) return;
      const load = new AbortController();
      loadRef.current = load;
      setLoading(true);
      setError(null);
      const to = addDays(from, WINDOW - 1);
      const cappedTo = daysBetween(to, horizonEnd) < 0 ? horizonEnd : to;
      try {
        const res = await fetchSlots(slug, service.id, from, cappedTo, load.signal);
        if (load.signal.aborted) return;
        fresh.current.at = Date.now();
        setSlotsByDate((prev) => {
          const next = { ...prev };
          for (let d = from; d <= cappedTo; d = addDays(d, 1)) next[d] = [];
          for (const day of res.days as PublicSlotsDay[]) {
            next[day.date] = day.slots;
          }
          return next;
        });
      } catch (err) {
        if (load.signal.aborted) return;
        const code = err instanceof ApiError ? err.code : undefined;
        if (code === 'SERVICE_NOT_FOUND') {
          onServiceGone(service.id);
        } else if (code === 'MASTER_NOT_FOUND' || code === 'BOOKING_UNAVAILABLE') {
          setError('unavailable');
        } else {
          setError('generic');
        }
      } finally {
        if (loadRef.current === load) {
          loadRef.current = null;
          setLoading(false);
        }
      }
    },
    [slug, service.id, horizonEnd, onServiceGone],
  );

  // Initial / service-change / refresh / return load.
  useEffect(() => {
    setSlotsByDate({});
    void loadWindow(today);
    return () => {
      loadRef.current?.abort();
      loadRef.current = null;
    };
  }, [loadWindow, today, refreshToken, returns]);

  // Back on the page (another app, tab, or the browser's history cache): a new
  // Baku day or old times are loaded again. The mark is set at once, so quick
  // switching and both events together make one reload.
  useEffect(() => {
    const onReturn = () => {
      const day = todayInBaku();
      const { current } = fresh;
      if (document.hidden || (day === current.day && Date.now() - current.at < FRESH_MS)) return;
      fresh.current = { day, at: Date.now() };
      setToday(day);
      setReturns((n) => n + 1);
    };
    document.addEventListener('visibilitychange', onReturn);
    window.addEventListener('pageshow', onReturn);
    return () => {
      document.removeEventListener('visibilitychange', onReturn);
      window.removeEventListener('pageshow', onReturn);
    };
  }, []);

  const freeDates = allDates.filter((d) => slotsByDate[d]?.length);
  const unloaded = allDates.filter((d) => slotsByDate[d] === undefined);
  // A picked day that has passed gives way to today.
  const selectedDate = (day && day < today ? today : day) ?? freeDates[0] ?? null;
  const daySlots = selectedDate ? slotsByDate[selectedDate] : undefined;

  // Where to go from a day without free time: the nearest free day, the later
  // one on a tie. A day on the way that is not loaded yet is loaded first, so
  // the day offered is really the nearest.
  const base = selectedDate ?? today;
  const nearest = allDates
    .filter((d) => d !== selectedDate && slotsByDate[d]?.length !== 0)
    .sort(
      (a, b) =>
        Math.abs(daysBetween(base, a)) - Math.abs(daysBetween(base, b)) ||
        daysBetween(a, b),
    )[0];
  const freeDay = slotsByDate[nearest] && nearest;
  let missing = freeDay ? undefined : nearest;
  if (missing && missing < base) {
    // Going back: the week that ends with it.
    missing = addDays(missing, 1 - WINDOW);
    if (missing < today) missing = today;
  }

  // One window at a time: the selected day, then the way to a free day, then
  // the days the client scrolled to.
  const toLoad =
    selectedDate && !daySlots
      ? selectedDate
      : ((daySlots?.length ? undefined : missing) ??
        unloaded.find((d) => d < addDays(today, seenDays)));
  useEffect(() => {
    if (toLoad && !loading && !error) void loadWindow(toLoad);
  }, [toLoad, loading, error, loadWindow]);

  // Keep the selected day in view (Back from the form, a language switch). Once
  // per day: a reload of the same day leaves the ribbon where the client put it.
  const inView = useRef<string | null>(null);
  useEffect(() => {
    const row = ribbon.current;
    const tile = row?.querySelector('[aria-selected="true"]');
    if (!row || !tile || inView.current === selectedDate) return;
    inView.current = selectedDate;
    const r = row.getBoundingClientRect();
    const b = tile.getBoundingClientRect();
    if (b.left < r.left || b.right > r.right) {
      row.scrollLeft += b.left - r.left - (r.width - b.width) / 2;
    }
  }, [selectedDate]);

  // A restored slot (TECH-39) may have passed or been taken: drop it once its
  // day is loaded, so «Davam et» is not active for a slot that is gone. A day
  // that has passed is never loaded.
  useEffect(() => {
    const day = selectedSlotDate ? slotsByDate[selectedSlotDate] : undefined;
    const passed = !!selectedSlotDate && selectedSlotDate < today;
    if (
      selectedSlot &&
      (passed || (day && !day.some((s) => s.startsAt === selectedSlot.startsAt)))
    ) {
      onSlotGone(returns > 0);
    }
  }, [selectedSlot, selectedSlotDate, slotsByDate, today, returns, onSlotGone]);

  // The warning is brought into view once, when it appears: after Back the page
  // is where the client left it, often below the warning.
  const root = useRef<HTMLDivElement>(null);
  const warned = useRef(maybeBooked);
  useEffect(() => {
    const message = root.current?.querySelector('[data-answer]');
    if (maybeBooked && !warned.current && message) {
      bringIntoView(message, root.current!.lastElementChild!);
    }
    warned.current = maybeBooked;
  }, [maybeBooked]);

  const emptyHorizon = !unloaded.length && !freeDates.length;

  // When a date is tapped: ensure its window is loaded.
  const selectDate = (date: string) => {
    onSelectDay(date);
    if (slotsByDate[date] === undefined && !loadRef.current) {
      void loadWindow(date);
    }
  };

  const canContinue = !!selectedSlot && error !== 'unavailable';

  return (
    <div ref={root} className="contents">
      {/* selected service summary with Change */}
      <div className="mt-2 flex flex-wrap items-center gap-3 rounded-lg bg-surface-raised py-2 pl-4 pr-2">
        <span className="flex min-w-[55%] flex-[1_1_min-content] flex-col">
          <span className="w-0 min-w-full truncate text-[15px] font-semibold">
            <bdi>{service.name}</bdi>
          </span>
          {/* text-primary: secondary on surfaceRaised fails AA in light theme */}
          <span className="text-[13px] text-primary">
            <span className="whitespace-nowrap">
              {formatDuration(service.durationMinutes, locale)}
            </span>
            {DOT}
            {formatMoney(service.priceAmount)}
          </span>
        </span>
        <button
          type="button"
          onClick={onChangeService}
          className="press ml-auto inline-flex min-h-touch items-center rounded-md px-3 text-sm font-semibold text-accent"
        >
          {t('steps.change')}
        </button>
      </div>

      <div className="mt-3 flex min-h-touch flex-wrap items-center justify-between gap-x-2 pb-2">
        <h2 className="text-lg font-bold">{t('steps.choose_time')}</h2>
        <span className="flex flex-wrap items-center gap-x-2 gap-y-1">
          {showTz && (
            <span className="inline-flex items-center gap-1 rounded-full bg-surface-raised px-2 py-0.5 text-xs">
              <Globe aria-hidden="true" className="h-3 w-3 shrink-0" />
              {t('common.baku_time')}
            </span>
          )}
          {!emptyHorizon && (
            <span className="text-sm font-medium text-secondary">
              {formatMonthRange(today, horizonEnd, locale)}
            </span>
          )}
        </span>
      </div>

      {error === 'unavailable' && (
        <Banner icon="alert" text={t('errors.unavailable')} />
      )}

      {maybeBooked && <Banner icon="alert" text={t('errors.maybe_booked')} />}

      {error === 'generic' && (
        <div
          role="alert"
          className="mt-3 flex flex-wrap items-center gap-3 rounded-lg border border-error bg-error-subtle p-4"
        >
          <span className="flex-[1_1_min-content] text-[13px]">{t('errors.error_generic')}</span>
          <button
            type="button"
            onClick={() => loadWindow(today)}
            className="press ml-auto inline-flex min-h-touch items-center rounded-md px-4 text-accent"
          >
            {t('form.retry')}
          </button>
        </div>
      )}

      {!emptyHorizon && error !== 'unavailable' && (
        <>
          <div
            ref={ribbon}
            onScroll={({ currentTarget: r }) => {
              // Three tiles ahead, so a day looks closed before it is reached.
              const seen =
                Math.ceil(((r.scrollLeft + r.clientWidth) / r.scrollWidth) * allDates.length) + 3;
              setSeenDays((n) => Math.max(n, seen));
            }}
            className="-mx-5 snap-x overflow-x-auto scroll-px-5 [scrollbar-width:none]"
          >
            {/* equal columns, as wide as the widest label; w-max is what makes them equal */}
            <div
              role="listbox"
              aria-label={t('steps.choose_time')}
              className="grid w-max auto-cols-[1fr] grid-flow-col gap-2 px-5 pb-2 pt-1"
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
                    className={`press flex min-h-[76px] min-w-[60px] snap-start flex-col items-center justify-center gap-0.5 whitespace-nowrap px-0.5 py-1.5 rounded-lg border-[1.5px] ${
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
                      <span className={`text-[11px] ${selected ? '' : 'text-secondary'}`}>
                        {t('time.closed')}
                      </span>
                    ) : (
                      // The hidden «0» makes this line as high as «Bağlı».
                      <span
                        aria-hidden="true"
                        className="grid place-items-center text-[11px] before:invisible before:content-['0'] before:[grid-area:1/1]"
                      >
                        <span
                          className={`h-1.5 w-1.5 rounded-full [grid-area:1/1] ${
                            !hasSlots
                              ? 'bg-transparent'
                              : selected
                                ? 'bg-on-accent'
                                : 'bg-success'
                          }`}
                        />
                      </span>
                    )}
                  </button>
                );
              })}
            </div>
          </div>

          {selectedDate && (
            <h3 className="mt-2 text-sm font-medium text-secondary">
              {formatLongDate(selectedDate, locale)}
            </h3>
          )}

          <SlotGroups
            loading={!daySlots && !error}
            slots={daySlots}
            selectedSlot={selectedSlot}
            onPick={(slot) => selectedDate && onSelectSlot(slot, selectedDate)}
            freeDay={freeDay && formatLongDate(freeDay, locale)}
            onFreeDay={() => {
              if (!freeDay) return;
              onSelectDay(freeDay);
              // The button goes away: keep the keyboard focus on the new day.
              const tiles = ribbon.current?.querySelectorAll<HTMLElement>('[role="option"]');
              tiles?.[allDates.indexOf(freeDay)]?.focus({ preventScroll: true });
            }}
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
              ? `${formatLongDate(selectedSlotDate, locale)}${DOT}${selectedSlot.localTime}`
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
  selectedSlot,
  onPick,
  freeDay,
  onFreeDay,
}: {
  loading: boolean;
  slots: PublicSlot[] | undefined;
  selectedSlot: PublicSlot | null;
  onPick: (slot: PublicSlot) => void;
  /** The day to offer when this one has no free time, as shown. */
  freeDay: string | undefined;
  onFreeDay: () => void;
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

  if (!slots) return null;

  if (slots.length === 0) {
    return (
      <div className="mt-3 rounded-lg border border-border-default bg-surface p-5 text-center shadow-card">
        <div className="text-balance text-base font-semibold">{t('no_slots_day')}</div>
        {freeDay && (
          <button
            type="button"
            onClick={onFreeDay}
            className="press mt-3 inline-block min-h-touch rounded-md bg-surface-raised px-3 py-2.5 text-center text-sm font-semibold"
          >
            {t.rich('next_free_day', {
              date: freeDay,
              day: (chunks) => <span className="block">{chunks}</span>,
            })}
          </button>
        )}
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
              <Icon className="h-4 w-4 shrink-0" aria-hidden="true" />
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
                      className={`press min-h-12 min-w-[84px] shrink-0 snap-start rounded-md border-[1.5px] px-3 text-[15px] font-semibold tabular-nums ${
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
