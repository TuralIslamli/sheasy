'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { AlertTriangle, ChevronLeft } from 'lucide-react';
import type {
  PublicMaster,
  PublicService,
  PublicSlot,
  PublicBookingConfirmation,
} from '@/lib/types';
import type { Locale } from '@/i18n/config';
import { ApiError, createBooking } from '@/lib/api-client';
import { newIdempotencyKey } from '@/lib/device';
import { toE164 } from '@/lib/phone';
import { initials } from '@/lib/initials';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';
import { ServiceList } from './ServiceList';
import { TimeStep } from './TimeStep';
import { BookingForm, type SubmitBanner } from './BookingForm';
import { Confirmation } from './Confirmation';

type Step = 1 | 2 | 3;

export function BookingFlow({ master }: { master: PublicMaster }) {
  const t = useTranslations();
  const locale = useLocale() as Locale;

  const [step, setStep] = useState<Step>(1);
  const [service, setService] = useState<PublicService | null>(null);
  const [slot, setSlot] = useState<PublicSlot | null>(null);
  const [slotDate, setSlotDate] = useState<string | null>(null);

  const [submitting, setSubmitting] = useState(false);
  const [banner, setBanner] = useState<SubmitBanner>(null);
  const [slotTakenToast, setSlotTakenToast] = useState(false);
  const [refreshToken, setRefreshToken] = useState(0);
  const [captchaResetToken, setCaptchaResetToken] = useState(0);
  const [confirmation, setConfirmation] =
    useState<PublicBookingConfirmation | null>(null);

  // Idempotency key is stable per (service, slot, phone) attempt; reused on
  // retry after a network error, regenerated on a fresh attempt.
  const idempotencyKey = useRef<string | null>(null);

  // Auto-dismiss the slot-taken toast after a few seconds.
  useEffect(() => {
    if (!slotTakenToast) return;
    const timer = setTimeout(() => setSlotTakenToast(false), 5000);
    return () => clearTimeout(timer);
  }, [slotTakenToast]);

  // --- browser history: one entry per step so Back returns to the previous
  //     step (D-53). We push on forward navigation and listen for popstate.
  const goTo = useCallback((next: Step, push: boolean) => {
    setStep(next);
    if (push && typeof window !== 'undefined') {
      window.history.pushState({ step: next }, '');
    }
  }, []);

  useEffect(() => {
    if (typeof window === 'undefined') return;
    // Seed the initial history state.
    window.history.replaceState({ step: 1 }, '');
    const onPop = (e: PopStateEvent) => {
      const s = (e.state?.step as Step) ?? 1;
      setStep(s);
      setBanner(null);
      // The slot-taken toast is kept: when the user is sent back to step 2
      // after SLOT_UNAVAILABLE, the toast must stay visible.
    };
    window.addEventListener('popstate', onPop);
    return () => window.removeEventListener('popstate', onPop);
  }, []);

  const handleSelectService = (s: PublicService) => {
    setService(s);
    setSlot(null);
    setSlotDate(null);
    goTo(2, true);
  };

  const handleChangeService = () => {
    window.history.back();
  };

  // FB-08: a tap only highlights the slot; the bottom «Davam et» advances.
  const handleSelectSlot = (s: PublicSlot, date: string) => {
    setSlot(s);
    setSlotDate(date);
  };

  const handleContinue = () => {
    if (!slot) return;
    setBanner(null);
    setSlotTakenToast(false);
    idempotencyKey.current = newIdempotencyKey();
    goTo(3, true);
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
    if (!service || !slot) return;
    const phone = toE164(values.national);
    if (!phone) return;
    if (!idempotencyKey.current) {
      idempotencyKey.current = newIdempotencyKey();
    }

    setSubmitting(true);
    setBanner(null);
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
      setConfirmation(data);
      // New top-level screen; a fresh key for any future attempt.
      idempotencyKey.current = null;
    } catch (err) {
      handleError(err);
    } finally {
      setSubmitting(false);
    }
  };

  const handleError = (err: unknown) => {
    if (err instanceof ApiError) {
      switch (err.code) {
        case 'SLOT_UNAVAILABLE':
          // Slot just taken: back to step 2 with a toast and a fresh fetch.
          setSlotTakenToast(true);
          setSlot(null);
          setSlotDate(null);
          setRefreshToken((n) => n + 1);
          idempotencyKey.current = null;
          window.history.back();
          return;
        case 'BOOKING_LIMIT_REACHED':
          setBanner('limit');
          return;
        case 'CAPTCHA_INVALID':
          // Reset the widget, keep form values and the selected slot.
          setBanner('captcha_failed');
          setCaptchaResetToken((n) => n + 1);
          return;
        case 'BOOKING_UNAVAILABLE':
        case 'BOOKING_REJECTED':
        case 'VALIDATION_ERROR':
        case 'PHONE_NOT_ALLOWED':
        default:
          setBanner('network');
          idempotencyKey.current = newIdempotencyKey();
          return;
      }
    }
    // Network / 5xx: keep the same Idempotency-Key for retry.
    setBanner('network');
  };

  if (confirmation) {
    return (
      <main className="mx-auto max-w-[480px] px-5 pb-10 pt-8">
        <Confirmation data={confirmation} />
        <Footer />
      </main>
    );
  }

  const name = master.displayName ?? '';

  return (
    <main
      className={`mx-auto max-w-[480px] px-5 ${
        step === 1 ? 'pb-10 pt-8' : 'pb-48'
      }`}
    >
      {step === 1 ? (
        <>
          <div className="flex min-h-[56px] items-center justify-between">
            <span
              className="font-wordmark text-xl text-accent"
              aria-label={t('common.wordmark')}
            >
              {t('common.wordmark')}
            </span>
            <LocaleSwitch />
          </div>
          <div className="mt-3 flex items-center gap-4">
            <span className="grid h-16 w-16 shrink-0 place-items-center rounded-full bg-accent-subtle text-[22px] font-semibold text-accent">
              {initials(name)}
            </span>
            <span className="flex min-w-0 flex-col">
              <h1 className="text-2xl font-bold">{name}</h1>
              <span className="text-sm text-secondary">
                {master.sectors
                  .map((s) => t(`sectors.${s}`))
                  .join(' · ')}
              </span>
            </span>
          </div>
          <Progress step={1} className="mt-5" />
        </>
      ) : (
        <header className="sticky top-0 z-30 -mx-5 bg-screen px-3 pb-2">
          <div className="flex min-h-[56px] items-center gap-2">
            <button
              type="button"
              aria-label={t('common.back')}
              onClick={() => window.history.back()}
              className="press grid min-h-touch min-w-touch place-items-center rounded-full text-primary active:bg-surface-raised"
            >
              <ChevronLeft className="h-5 w-5" aria-hidden="true" />
            </button>
            <span className="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-accent-subtle text-[13px] font-semibold text-accent">
              {initials(name)}
            </span>
            <span className="flex min-w-0 flex-1 flex-col">
              <span className="truncate text-sm font-semibold">{name}</span>
              <span className="text-xs text-secondary">
                {t('steps.counter', { step })}
              </span>
            </span>
            <LocaleSwitch />
          </div>
          <Progress step={step} className="px-2" />
        </header>
      )}

      {step === 1 && (
        <ServiceList
          services={master.services}
          onSelect={handleSelectService}
        />
      )}

      {step === 2 && service && (
        <TimeStep
          slug={master.slug}
          service={service}
          onChangeService={handleChangeService}
          selectedSlot={slot}
          selectedSlotDate={slotDate}
          onSelectSlot={handleSelectSlot}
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
