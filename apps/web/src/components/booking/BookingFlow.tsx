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
import { hasContactInName } from '@/lib/validation';
import { initials } from '@/lib/initials';
import { LocaleSwitch } from '@/components/LocaleSwitch';
import { Footer } from '@/components/Footer';
import { ServiceList } from './ServiceList';
import { TimeStep } from './TimeStep';
import {
  BookingForm,
  type ServerFieldErrors,
  type SubmitBanner,
} from './BookingForm';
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
  const [serverFieldErrors, setServerFieldErrors] =
    useState<ServerFieldErrors>({});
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
      // A server field error belongs to the form left behind: a reopened
      // form starts clean.
      setServerFieldErrors({});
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

  const handleSelectSlot = (s: PublicSlot, date: string) => {
    setSlot(s);
    setSlotDate(date);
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
    setServerFieldErrors({});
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
      handleError(err, values.name);
    } finally {
      setSubmitting(false);
    }
  };

  const handleError = (err: unknown, clientName: string) => {
    if (err instanceof ApiError) {
      switch (err.code) {
        case 'SLOT_UNAVAILABLE':
          // Slot just taken: back to step 2 with a toast and a fresh fetch.
          setSlotTakenToast(true);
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
          // Master turned online booking off: no retry.
          setBanner('unavailable');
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
                f.code === 'format' && hasContactInName(clientName)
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
    <main className="mx-auto max-w-[480px] px-5 pb-10 pt-8">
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
        </>
      ) : (
        <div className="-mx-2 flex min-h-[56px] items-center justify-between">
          <button
            type="button"
            aria-label={t('common.back')}
            onClick={() => window.history.back()}
            className="grid h-touch w-touch place-items-center rounded-full text-primary"
          >
            <ChevronLeft className="h-5 w-5" aria-hidden="true" />
          </button>
          <span className="flex min-w-0 flex-1 items-center gap-2">
            <span className="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-accent-subtle text-[13px] font-semibold text-accent">
              {initials(name)}
            </span>
            <span className="truncate text-sm font-semibold">{name}</span>
          </span>
          <LocaleSwitch />
        </div>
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
          onSelectSlot={handleSelectSlot}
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

/** `{field, code}` entries from `details.fields` of a VALIDATION_ERROR. */
function validationFields(
  details?: Record<string, unknown>,
): { field: string; code?: unknown }[] {
  const fields = details?.fields;
  if (!Array.isArray(fields)) return [];
  return fields.filter((f) => typeof f?.field === 'string');
}
