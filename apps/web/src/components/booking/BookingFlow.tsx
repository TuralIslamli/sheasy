'use client';

import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { useSearchParams } from 'next/navigation';
import { AlertTriangle, ChevronLeft } from 'lucide-react';
import type {
  PublicMaster,
  PublicService,
  PublicSlot,
  PublicBookingConfirmation,
} from '@/lib/types';
import type { Locale } from '@/i18n/config';
import { ApiError, createBooking, fetchMaster } from '@/lib/api-client';
import { newIdempotencyKey } from '@/lib/device';
import { DOT } from '@/lib/format';
import { toE164 } from '@/lib/phone';
import { hasContactInName, type BookingFormValues } from '@/lib/validation';
import { initials } from '@/lib/initials';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';
import { MasterAddress } from './MasterAddress';
import { ServiceList } from './ServiceList';
import { TimeStep } from './TimeStep';
import {
  Banner,
  BookingForm,
  type ServerFieldErrors,
  type SubmitBanner,
} from './BookingForm';
import { Confirmation } from './Confirmation';
import { UnavailablePage } from './UnavailablePage';
import { isBookableDate } from './dates';

// useLayoutEffect warns during SSR in React 18; it only matters in the browser.
const useClientLayoutEffect =
  typeof window === 'undefined' ? useEffect : useLayoutEffect;

type Step = 1 | 2 | 3;

/** Name, phone and consent per master slug (D-177), while the document lives.
 *  PII: memory only (D-118). Written in the browser only: on the server this
 *  map would be shared by all visitors. Exported for tests only. */
export const drafts = new Map<string, BookingFormValues>();

/** The step shown: the one requested in `?step=`, capped by what is selected
 *  (a direct `?step=3` or a refresh without selection falls back to step 1). */
export function resolveStep(
  requested: string | null,
  hasService: boolean,
  hasSlot: boolean,
): Step {
  const n = Number(requested);
  if (n === 3 && hasService && hasSlot) return 3;
  if (n >= 2 && hasService) return 2;
  return 1;
}

/** Page languages of the history entries behind this one, as far as known:
 *  goTo adds to them, a language switch (router.replace) drops them. */
const backLocales = (): string[] => window.history.state?.backLocales ?? [];

export function BookingFlow({ master }: { master: PublicMaster }) {
  const t = useTranslations();
  const locale = useLocale() as Locale;

  const searchParams = useSearchParams();
  const [service, setService] = useState<PublicService | null>(null);
  const [slot, setSlot] = useState<PublicSlot | null>(null);
  const [slotDate, setSlotDate] = useState<string | null>(null);
  // The day the client picked; outlives the time when that is taken (TECH-136).
  const [day, setDay] = useState<string | null>(null);
  // TECH-179: the time that vanished from the time step is the one of an
  // unanswered attempt, so it may be the client's own booking.
  const [maybeBooked, setMaybeBooked] = useState(false);

  // TECH-39: a language switch changes the [locale] segment, which remounts
  // this component. The selection (no PII) is kept in sessionStorage per slug
  // and restored before paint, so the client stays on the same step.
  const storageKey = `sheasy:booking:${master.slug}`;
  const [restored, setRestored] = useState(false);
  // Idempotency key is stable per (service, slot, phone) attempt; reused on
  // retry after a network error, regenerated on a fresh attempt.
  const idempotencyKey = useRef<string | null>(null);
  // TECH-22: an earlier attempt for this slot ended without an answer
  // (network / 5xx), so the booking may already exist on the server.
  const unansweredAttempt = useRef(false);
  // Body the current key was used with; a changed body needs a new key
  // (same key + other body = 409 IDEMPOTENCY_CONFLICT). Memory only, never stored.
  const keyedBody = useRef<string | null>(null);
  // `serviceId|startsAt` of the attempt the key and the flag belong to.
  const attemptFor = useRef<string | null>(null);
  // TECH-45: key restored after a reload; the body it was used with is not
  // stored (PII), so the first submit reuses it whatever the body is.
  const keyBodyUnknown = useRef(false);

  // TECH-45: key + flag (no PII, D-118) survive a reload; cleared once the
  // server gave a definite answer (no key and no flag left).
  const attemptKey = `${storageKey}:attempt`;
  const saveAttempt = (unanswered = unansweredAttempt.current) => {
    try {
      if (idempotencyKey.current || unanswered) {
        sessionStorage.setItem(
          attemptKey,
          JSON.stringify({
            key: idempotencyKey.current,
            unanswered,
            for: attemptFor.current,
          }),
        );
      } else {
        sessionStorage.removeItem(attemptKey);
      }
    } catch {
      // storage unavailable: the attempt is just not kept across a reload
    }
  };

  useClientLayoutEffect(() => {
    try {
      const saved = JSON.parse(sessionStorage.getItem(storageKey) ?? 'null');
      const s = master.services.find((x) => x.id === saved?.serviceId);
      if (s) {
        setService(s);
        const slotOk =
          typeof saved.slot?.startsAt === 'string' &&
          typeof saved.slot.localTime === 'string' &&
          isBookableDate(saved.slotDate);
        if (slotOk) {
          setSlot(saved.slot);
          setSlotDate(saved.slotDate);
        }
        if (isBookableDate(saved.day)) setDay(saved.day);
        else if (slotOk) setDay(saved.slotDate);
        setMaybeBooked(saved.maybeBooked === true);
      }
    } catch {
      // storage unavailable or corrupt: start from step 1
    }
    try {
      const a = JSON.parse(sessionStorage.getItem(attemptKey) ?? 'null');
      if (typeof a?.key === 'string') {
        idempotencyKey.current = a.key;
        keyBodyUnknown.current = true;
      }
      unansweredAttempt.current = a?.unanswered === true;
      attemptFor.current = typeof a?.for === 'string' ? a.for : null;
    } catch {
      // corrupt: a fresh attempt
    }
    setRestored(true);
  }, [storageKey, attemptKey, master.services]);
  useEffect(() => {
    if (!restored) return; // do not overwrite the saved selection before it is read
    try {
      sessionStorage.setItem(
        storageKey,
        JSON.stringify({ serviceId: service?.id, slot, slotDate, day, maybeBooked }),
      );
    } catch {
      // private mode / quota: progress is just not kept across a language switch
    }
  }, [restored, storageKey, service, slot, slotDate, day, maybeBooked]);

  const [submitting, setSubmitting] = useState(false);
  const [banner, setBanner] = useState<SubmitBanner>(null);
  const [slotTakenToast, setSlotTakenToast] = useState(false);
  const [refreshToken, setRefreshToken] = useState(0);
  const [captchaResetToken, setCaptchaResetToken] = useState(0);
  const [serverFieldErrors, setServerFieldErrors] =
    useState<ServerFieldErrors>({});
  const [confirmation, setConfirmation] =
    useState<{ data: PublicBookingConfirmation; clientPhone: string } | null>(null);

  // Services shown on step 1; reloaded after SERVICE_NOT_FOUND.
  const [current, setCurrent] = useState(master);
  const [serviceGone, setServiceGone] = useState(false);
  const saveDraft = useCallback(
    (values: BookingFormValues) => {
      drafts.set(master.slug, values);
    },
    [master.slug],
  );

  // Auto-dismiss the slot-taken toast after a few seconds.
  useEffect(() => {
    if (!slotTakenToast) return;
    const timer = setTimeout(() => setSlotTakenToast(false), 5000);
    return () => clearTimeout(timer);
  }, [slotTakenToast]);

  // --- browser history: the step lives in `?step=` so Back/Forward and iOS
  //     swipe move between steps (D-53). Native pushState is synced by the
  //     App Router (Next >= 14.1): it keeps `__NA` in the entry, so popstate is
  //     a client-side restore, not a full reload, and no server request is made.
  const requestedStep = searchParams.get('step');
  const step = resolveStep(requestedStep, !!service, !!(slot && slotDate));

  // TECH-179, rule 13: what the client looks at when the answer of a submit
  // comes; the browser's Back works while it runs. Nothing after an unmount.
  const attempt = `${service?.id}|${slot?.startsAt}`;
  const shown = useRef({ step, attempt });
  shown.current = { step, attempt };
  useEffect(
    () => () => {
      shown.current = { step: 1, attempt: '' };
    },
    [],
  );

  // Leaving or re-entering a step drops the form banner and the server field
  // errors (a reopened form starts clean); the slot-taken toast is kept so it
  // stays visible on step 2 after SLOT_UNAVAILABLE.
  useEffect(() => {
    setBanner(null);
    setServerFieldErrors({});
  }, [step]);

  // TECH-166: a move forward shows the new screen from its top. Once that screen
  // is rendered, so the place in the old one is kept for Back.
  const movedForward = useRef(false);
  useClientLayoutEffect(() => {
    if (!movedForward.current) return;
    movedForward.current = false;
    document.documentElement.scrollTop = 0;
  }, [step, confirmation]);

  const goTo = (next: Step) => {
    movedForward.current = true;
    const params = new URLSearchParams(searchParams.toString());
    params.set('step', String(next));
    // A stale `?step=` (direct link / refresh) is replaced, so Back does not
    // land on a step that cannot be shown.
    const stale = (requestedStep ?? '1') !== String(step);
    window.history[stale ? 'replaceState' : 'pushState'](
      { backLocales: stale ? backLocales() : [...backLocales(), locale] },
      '',
      `?${params.toString()}`,
    );
  };

  // The page itself returns to an earlier step after a rejection. An entry in
  // another language would remount the page and lose the message and the form
  // (CAND-W1), so then the current entry becomes that step.
  const returnTo = useCallback(
    (target: Step, entriesBack: number) => {
      const behind = backLocales();
      if (behind[behind.length - entriesBack] === locale) {
        window.history.go(-entriesBack);
        return;
      }
      const params = new URLSearchParams(window.location.search);
      params.set('step', String(target));
      window.history.replaceState(
        { backLocales: behind },
        '',
        `?${params.toString()}`,
      );
    },
    [locale],
  );

  const handleSelectService = (s: PublicService) => {
    setServiceGone(false);
    setMaybeBooked(false);
    setService(s);
    setSlot(null);
    setSlotDate(null);
    setDay(null);
    goTo(2);
  };

  const handleChangeService = () => {
    window.history.back();
  };

  // FB-08: a tap only highlights the slot; the bottom «Davam et» advances.
  const handleSelectSlot = (s: PublicSlot, date: string) => {
    setMaybeBooked(false);
    setSlot(s);
    setSlotDate(date);
    setDay(date);
  };

  const handleSlotGone = useCallback(
    (returned: boolean) => {
      setSlot(null);
      setSlotDate(null);
      const unanswered = unansweredAttempt.current || submitting;
      if (unanswered && attemptFor.current === attempt) setMaybeBooked(true);
      else if (returned) setSlotTakenToast(true);
    },
    [attempt, submitting],
  );

  // The service was deleted or hidden meanwhile: step 1 with a fresh list.
  const dropService = useCallback(
    (goneId: string) => {
      const withoutGone = (m: PublicMaster) => ({
        ...m,
        services: m.services.filter((s) => s.id !== goneId),
      });
      setServiceGone(true);
      setService(null);
      setSlot(null);
      setSlotDate(null);
      setDay(null);
      setCurrent(withoutGone);
      // If the reload fails, the old list without this service stays.
      fetchMaster(master.slug).then(
        (m) => setCurrent(withoutGone(m)),
        () => {},
      );
    },
    [master.slug],
  );

  const handleServiceGone = useCallback(
    (goneId: string) => {
      dropService(goneId);
      returnTo(1, 1);
    },
    [dropService, returnTo],
  );

  const handleContinue = () => {
    if (!slot) return;
    setBanner(null);
    setSlotTakenToast(false);
    setDay(slotDate); // another day may have been looked at since
    // TECH-45: the same slot again after «maybe booked» is still the same
    // attempt: keep the key (a replay can return the booking) and the flag.
    // While a submit runs they are its own, whatever time is chosen.
    if (!submitting && !(unansweredAttempt.current && attemptFor.current === attempt)) {
      idempotencyKey.current = newIdempotencyKey();
      unansweredAttempt.current = false;
      attemptFor.current = null;
      keyBodyUnknown.current = false;
      saveAttempt();
    }
    goTo(3);
  };

  const handleChangeTime = () => {
    window.history.back();
  };

  const handleSubmit = async (values: {
    name: string;
    national: string;
    consent: boolean;
    captchaToken: string | null;
    website: string;
  }) => {
    // One submit at a time, also from the form of another time.
    if (!service || !slot || submitting) return;
    const phone = toE164(values.national);
    if (!phone) return;
    const body = JSON.stringify([service.id, slot.startsAt, values.name.trim(), phone, locale]);
    if (attemptFor.current && attemptFor.current !== attempt) {
      // Another time was chosen while the earlier submit ran: a new attempt.
      idempotencyKey.current = null;
      unansweredAttempt.current = false;
      keyBodyUnknown.current = false;
    }
    const bodyUnknown = keyBodyUnknown.current;
    if (!idempotencyKey.current || (keyedBody.current !== body && !bodyUnknown)) {
      idempotencyKey.current = newIdempotencyKey();
    }
    keyedBody.current = body;
    keyBodyUnknown.current = false;
    attemptFor.current = attempt;

    setSubmitting(true);
    setBanner(null);
    setServerFieldErrors({});
    // A reload before the answer comes leaves an unanswered attempt.
    saveAttempt(true);
    try {
      const data = await createBooking(
        master.slug,
        {
          serviceId: service.id,
          startsAt: slot.startsAt,
          clientName: values.name.trim(),
          clientPhone: phone,
          consentAccepted: values.consent,
          locale,
          website: values.website,
          captchaToken: values.captchaToken ?? undefined,
        },
        idempotencyKey.current,
      );
      movedForward.current = true;
      setConfirmation({ data, clientPhone: phone });
      drafts.delete(master.slug);
      // New top-level screen; a fresh key for any future attempt.
      idempotencyKey.current = null;
      unansweredAttempt.current = false;
      try {
        sessionStorage.removeItem(storageKey);
        sessionStorage.removeItem(attemptKey);
      } catch {
        // ignore
      }
    } catch (err) {
      const { step: at, attempt: current } = shown.current;
      const left = at !== 3 || current !== attempt;
      handleError(err, bodyUnknown, values, left);
      if (left) {
        // Not an error of what is on the screen now.
        setBanner(null);
        setServerFieldErrors({});
        // A definite refusal: there is no booking to warn about.
        if (!unansweredAttempt.current) setMaybeBooked(false);
      }
      saveAttempt();
    } finally {
      setSubmitting(false);
    }
  };

  const handleError = (
    err: unknown,
    bodyUnknown: boolean,
    values: BookingFormValues,
    left: boolean,
  ) => {
    const unanswered = !(err instanceof ApiError) || err.httpStatus >= 500;
    if (err instanceof ApiError) {
      switch (err.code) {
        case 'SLOT_UNAVAILABLE':
          if (unansweredAttempt.current) {
            // Likely the client's own booking (replay key expired, BOOKING-02
            // QA): stay here and suggest calling the master, not re-booking.
            setBanner('maybe_booked');
            if (left) setRefreshToken((n) => n + 1);
            return;
          }
          // Slot just taken: back to step 2 with a toast and a fresh fetch.
          if (!left || shown.current.step === 2) setSlotTakenToast(true);
          if (shown.current.attempt === attempt) {
            setSlot(null);
            setSlotDate(null);
          }
          setRefreshToken((n) => n + 1);
          idempotencyKey.current = null;
          if (!left) returnTo(2, 1);
          return;
        case 'SERVICE_NOT_FOUND':
          idempotencyKey.current = null;
          if (left) return;
          if (service) dropService(service.id);
          returnTo(1, 2);
          return;
        case 'BOOKING_LIMIT_REACHED':
          setBanner('limit');
          idempotencyKey.current = newIdempotencyKey();
          return;
        case 'CAPTCHA_INVALID':
          // Reset the widget, keep form values and the selected slot.
          setBanner('captcha_failed');
          setCaptchaResetToken((n) => n + 1);
          idempotencyKey.current = newIdempotencyKey();
          return;
        case 'IDEMPOTENCY_CONFLICT':
          if (bodyUnknown) {
            // Restored key, other name/phone than before the reload: a new
            // key; the flag stays (the earlier attempt may still exist).
            setBanner('network');
            idempotencyKey.current = newIdempotencyKey();
            return;
          }
          // The body is unchanged (a changed body already got a new key), so
          // the first request with this key is still running: keep the key,
          // the retry gets its replay (BookingIdempotency.claim).
          setBanner('network');
          unansweredAttempt.current = true;
          return;
        case 'BOOKING_UNAVAILABLE':
        case 'MASTER_NOT_FOUND':
          // Master turned online booking off or is gone: no retry. A definite 4xx:
          // the next attempt gets a new key (TECH-22).
          setBanner('unavailable');
          idempotencyKey.current = newIdempotencyKey();
          return;
        case 'PHONE_NOT_ALLOWED':
          setServerFieldErrors({ phone: 'err_phone' });
          idempotencyKey.current = newIdempotencyKey();
          return;
        case 'VALIDATION_ERROR': {
          const fields: ServerFieldErrors = {};
          for (const f of validationFields(err.details)) {
            // PO 22.12: `format` for a link, @ or phone number in the name has
            // its own text; other `format` reasons (an invisible character,
            // Zalgo) keep the general one.
            if (f.field === 'clientName')
              fields.name =
                f.code === 'format' && hasContactInName(values.name)
                  ? 'err_name_format'
                  : 'err_name';
            if (f.field === 'clientPhone') fields.phone = 'err_phone';
          }
          if (fields.name || fields.phone) setServerFieldErrors(fields);
          else setBanner('check_fields');
          idempotencyKey.current = newIdempotencyKey();
          return;
        }
        case 'BOOKING_REJECTED':
          // The same form is refused every time: no retry (D-176).
          setBanner('rejected');
          idempotencyKey.current = newIdempotencyKey();
          return;
        default:
          setBanner('network');
          // 5xx: the server may have saved the booking, retry with the same
          // key. A definite 4xx answer: the next attempt gets a new key.
          if (unanswered) unansweredAttempt.current = true;
          else idempotencyKey.current = newIdempotencyKey();
          return;
      }
    }
    // Network / 5xx: keep the same Idempotency-Key for retry.
    unansweredAttempt.current = true;
    setBanner(navigator.onLine ? 'network' : 'offline');
  };

  if (confirmation) {
    return (
      <main className="mx-auto max-w-[480px] px-5 pb-10 pt-8">
        <Confirmation {...confirmation} />
        <Footer />
      </main>
    );
  }

  // The removed service was the last one, or the master closed online booking.
  if (!current.bookingAvailable) {
    return (
      <UnavailablePage displayName={master.displayName} sectors={master.sectors} />
    );
  }

  const name = master.displayName ?? '';

  return (
    <main
      className={`mx-auto max-w-[480px] px-5 ${
        step === 1 ? 'pb-10 pt-8' : 'flex min-h-dvh flex-col'
      }`}
    >
      {step === 1 ? (
        <>
          <div className="flex min-h-[56px] items-center justify-between">
            <span
              className="font-wordmark text-xl text-accent [-webkit-text-size-adjust:100%] [text-size-adjust:100%]"
              aria-label={t('common.wordmark')}
            >
              {t('common.wordmark')}
            </span>
            <LocaleSwitch disabled={submitting} />
          </div>
          <div className="mt-3 flex flex-wrap items-center gap-x-4 gap-y-2">
            <span className="grid h-16 w-16 shrink-0 place-items-center rounded-full bg-accent-subtle text-[22px] font-semibold text-accent [-webkit-text-size-adjust:100%] [text-size-adjust:100%]">
              {initials(name)}
            </span>
            <span className="flex min-w-0 flex-[1_1_min-content] flex-col">
              <h1 className="break-words text-2xl font-bold">
                <bdi>{name}</bdi>
              </h1>
              <span className="text-sm text-secondary">
                {master.sectors
                  .map((s) => t(`sectors.${s}`))
                  .join(DOT)}
              </span>
            </span>
          </div>
          <MasterAddress address={current.address} />
          <Progress step={1} className="mt-5" />
        </>
      ) : (
        <header className="sticky top-0 z-30 -mx-5 bg-screen px-3 pb-2">
          {/* gap-1 below 360 px: «Addım 2 / 3» needs the room (TECH-69). When there
              is none the avatar goes, then the switch takes a second line (TECH-142). */}
          <div className="flex min-h-[56px] flex-wrap items-center gap-1 min-[360px]:gap-2">
            <button
              type="button"
              aria-label={t('common.back')}
              disabled={submitting}
              onClick={() => window.history.back()}
              className="press grid min-h-touch min-w-touch place-items-center rounded-full text-primary enabled:active:bg-surface-raised disabled:opacity-50"
            >
              <ChevronLeft className="h-5 w-5" aria-hidden="true" />
            </button>
            {/* 0–40 px wide (44 from 360): an avatar without room wraps to a second, clipped line */}
            <span className="flex h-9 max-w-10 flex-[999999_1_0px] flex-wrap overflow-hidden min-[360px]:max-w-11">
              <i className="h-9 w-0" />
              <span className="h-9 w-10 shrink-0 min-[360px]:w-11">
                <span className="grid h-9 w-9 place-items-center rounded-full bg-accent-subtle text-[13px] font-semibold text-accent [-webkit-text-size-adjust:100%] [text-size-adjust:100%]">
                  {initials(name)}
                </span>
              </span>
            </span>
            <span className="-ml-1 flex flex-[999_0_auto] flex-col min-[360px]:-ml-2">
              <span className="w-0 min-w-full truncate text-sm font-semibold">
                <bdi>{name}</bdi>
              </span>
              <span className="whitespace-nowrap text-xs text-secondary">
                {t('steps.counter', { step })}
              </span>
            </span>
            <div className="flex-[1_0_132px] [container-type:inline-size]">
              {/* as wide as this only on its own line */}
              <div className="ml-auto w-max [@container(min-width:200px)]:mb-2">
                <LocaleSwitch disabled={submitting} />
              </div>
            </div>
          </div>
          <Progress step={step} className="px-2" />
        </header>
      )}

      {step === 1 && (
        <>
          {serviceGone && (
            // Sticky: Back restores the old scroll position of a long list.
            <div className="sticky top-0 z-30 bg-screen pb-1">
              <Banner icon="alert" text={t('errors.service_unavailable')} />
            </div>
          )}
          <ServiceList
            services={current.services}
            onSelect={handleSelectService}
          />
        </>
      )}

      {step === 2 && service && (
        <TimeStep
          slug={master.slug}
          service={service}
          onChangeService={handleChangeService}
          selectedSlot={slot}
          selectedSlotDate={slotDate}
          day={day}
          onSelectDay={setDay}
          onSelectSlot={handleSelectSlot}
          onSlotGone={handleSlotGone}
          maybeBooked={maybeBooked}
          onServiceGone={handleServiceGone}
          onContinue={handleContinue}
          refreshToken={refreshToken}
        />
      )}

      {step === 3 && service && slot && slotDate && (
        <BookingForm
          service={service}
          slot={slot}
          date={slotDate}
          captchaRequired={master.captchaRequired}
          submitting={submitting}
          banner={banner}
          captchaResetToken={captchaResetToken}
          serverFieldErrors={serverFieldErrors}
          draft={drafts.get(master.slug)}
          onDraftChange={saveDraft}
          onChangeTime={handleChangeTime}
          onSubmit={handleSubmit}
        />
      )}

      {step === 1 && <Footer />}

      {slotTakenToast && (
        <div
          role="status"
          aria-live="polite"
          className="fixed left-4 right-4 top-4 z-50 mx-auto flex max-w-[448px] items-center gap-3 rounded-lg border border-border-strong bg-surface-raised p-4 shadow-elevated"
        >
          <AlertTriangle className="h-5 w-5 shrink-0 text-warning" aria-hidden />
          <span className="text-sm">{t('time.slot_taken')}</span>
        </div>
      )}
    </main>
  );
}

/** 3-segment progress bar; decorative — the step counter carries the text. */
function Progress({ step, className = '' }: { step: Step; className?: string }) {
  return (
    <div aria-hidden="true" className={`flex gap-1 ${className}`}>
      {[1, 2, 3].map((i) => (
        <i
          key={i}
          className={`block h-1 flex-1 rounded-full ${
            i <= step ? 'bg-accent-fill' : 'bg-border-default'
          }`}
        />
      ))}
    </div>
  );
}

/** `{field, code}` entries from `details.fields` of a VALIDATION_ERROR. */
function validationFields(
  details?: Record<string, unknown>,
): { field: string; code?: unknown }[] {
  const fields = details?.fields;
  if (!Array.isArray(fields)) return [];
  return fields.filter((f) => typeof f?.field === 'string');
}
