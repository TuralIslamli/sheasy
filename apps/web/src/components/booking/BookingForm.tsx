'use client';

import { useEffect, useRef, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { AlertTriangle, Check, WifiOff } from 'lucide-react';
import type { PublicService, PublicSlot } from '@/lib/types';
import type { Locale } from '@/i18n/config';
import { DOT, formatDuration, formatLongDate, formatMoney } from '@/lib/format';
import { editNational, maskNational } from '@/lib/phone';
import {
  validateBookingForm,
  isBookingFormValid,
  type BookingFormValues,
} from '@/lib/validation';
import { longWord } from '@/components/longWord';
import { TurnstileWidget } from './TurnstileWidget';
import { ActionBar, ctaClass } from './ActionBar';

export type SubmitBanner =
  | 'limit'
  | 'captcha_failed'
  | 'network'
  | 'offline'
  | 'maybe_booked'
  | 'unavailable'
  | 'check_fields'
  | 'rejected'
  | null;

/** Fields the server rejected (VALIDATION_ERROR / PHONE_NOT_ALLOWED): the text to show there. */
export interface ServerFieldErrors {
  name?: 'err_name' | 'err_name_format';
  phone?: 'err_phone';
}

interface Props {
  service: PublicService;
  slot: PublicSlot;
  date: string;
  captchaRequired: boolean;
  submitting: boolean;
  banner: SubmitBanner;
  /** Bump to reset the Turnstile widget (after CAPTCHA_INVALID). */
  captchaResetToken: number;
  serverFieldErrors?: ServerFieldErrors;
  /** Values to start with, and where to keep them. PII: memory only, never stored. */
  draft?: BookingFormValues;
  onDraftChange?: (values: BookingFormValues) => void;
  onChangeTime: () => void;
  onSubmit: (values: {
    name: string;
    national: string;
    consent: boolean;
    captchaToken: string | null;
    website: string;
  }) => void;
}

export function BookingForm({
  service,
  slot,
  date,
  captchaRequired,
  submitting,
  banner,
  captchaResetToken,
  serverFieldErrors,
  draft,
  onDraftChange,
  onChangeTime,
  onSubmit,
}: Props) {
  const t = useTranslations();
  const locale = useLocale() as Locale;

  const [name, setName] = useState(draft?.name ?? '');
  const [national, setNational] = useState(draft?.national ?? '');
  const [consent, setConsent] = useState(draft?.consent ?? false); // not pre-ticked (D-48)
  const [captchaToken, setCaptchaToken] = useState<string | null>(null);
  const [website, setWebsite] = useState(''); // honeypot
  const [touched, setTouched] = useState(false);
  // The CTA stays disabled while invalid, so field errors show on blur.
  const [blurred, setBlurred] = useState({ name: false, phone: false });
  // Server-rejected fields; cleared when the client edits that field.
  const [serverErr, setServerErr] = useState<ServerFieldErrors>({});
  // An insertion into the phone field was refused; the number did not change.
  const [phoneRefused, setPhoneRefused] = useState(false);
  useEffect(
    () => onDraftChange?.({ name, national, consent }),
    [onDraftChange, name, national, consent],
  );
  useEffect(() => setServerErr(serverFieldErrors ?? {}), [serverFieldErrors]);

  const form = useRef<HTMLFormElement>(null);
  const awaitingAnswer = useRef(false);
  // TECH-160: once per submit, the first message of its answer (`data-answer`) is
  // brought between the header and the bar. No deps: a field error is rendered
  // one render later than `submitting` ends.
  useEffect(() => {
    const message = form.current?.querySelector('[data-answer]');
    if (!awaitingAnswer.current || submitting || !message) return;
    awaitingAnswer.current = false;
    bringIntoView(message, form.current!.lastElementChild!); // ActionBar
  });

  const values: BookingFormValues = { name, national, consent };
  const errors = validateBookingForm(values);
  const formValid = isBookingFormValid(values);
  const blocked =
    banner === 'limit' ||
    banner === 'maybe_booked' ||
    banner === 'unavailable' ||
    banner === 'rejected';
  const showErrors = touched;
  const nameError =
    (showErrors || blurred.name ? errors.name : undefined) ?? serverErr.name;
  const phoneError =
    (showErrors || blurred.phone ? errors.phone : undefined) ?? serverErr.phone;
  // One line under the phone field; the refusal does not make the number invalid.
  const phoneMessage =
    serverErr.phone ?? (phoneRefused ? 'err_phone_not_az' : phoneError);
  const ctaDisabled =
    submitting || !formValid || blocked || !!serverErr.name || !!serverErr.phone;

  /** `value` and `caret` are the field after the edit, `inserted` is what it added. */
  const editPhone = (
    input: HTMLInputElement,
    value: string,
    caret: number,
    inserted: string,
    forwardDelete = false,
  ) => {
    const edit = editNational(national, value, caret, forwardDelete, inserted);
    if (edit.refused) {
      if (inserted.length > 1) setPhoneRefused(true);
    } else if (edit.digits !== national || inserted.length > 1) {
      setPhoneRefused(false);
    }
    // The server refused this number: its error goes only when the number changes.
    if (edit.digits !== national) setServerErr((s) => ({ ...s, phone: undefined }));
    const text = maskNational(edit.digits);
    // A refused paste has not touched the field: the selection stays too.
    if (edit.refused && input.value === text) return;
    // Written here, so React finds the value in place and keeps the cursor.
    input.value = text;
    input.setSelectionRange(edit.caret, edit.caret);
    setNational(edit.digits);
  };

  const handleSubmit = () => {
    setTouched(true);
    if (!formValid) return;
    awaitingAnswer.current = true;
    onSubmit({ name, national, consent, captchaToken, website });
  };

  const ctaLabel =
    banner === 'network' || banner === 'offline' ? t('form.retry') : t('form.cta');

  // Disabled CTA names the first thing that is missing (FB-08, D-176).
  const missing =
    errors.name ??
    (errors.phone && errors.consent
      ? 'hint_phone_consent'
      : errors.phone
        ? 'hint_phone'
        : errors.consent
          ? 'hint_consent'
          : (serverErr.name ?? serverErr.phone));
  const hint =
    submitting || blocked || !missing ? undefined : t(`form.${missing}`);

  return (
    <div className="contents">
      {/* summary */}
      <div className="mt-2 flex flex-wrap items-center gap-3 rounded-lg bg-surface-raised py-2 pl-4 pr-2">
        <span className="flex min-w-[55%] flex-[1_1_min-content] flex-col">
          {/* The price goes to the next line; only a name longer than the whole line gets «…». */}
          <span className="flex flex-wrap text-[15px] font-semibold">
            <span className="grid max-w-full grid-cols-[minmax(0,max-content)_max-content]">
              <span className="truncate">
                <bdi>{service.name}</bdi>
              </span>
              <span className="whitespace-pre">{DOT}</span>
            </span>
            <span className="whitespace-nowrap">{formatMoney(service.priceAmount)}</span>
          </span>
          {/* text-primary: secondary on surfaceRaised is 4.39:1 in light theme (below AA) */}
          <span className="text-[13px] text-primary">
            {`${formatLongDate(date, locale)}${DOT}${slot.localTime}${DOT}`}
            <span className="whitespace-nowrap">
              {formatDuration(service.durationMinutes, locale)}
            </span>
          </span>
        </span>
        <button
          type="button"
          disabled={submitting}
          onClick={onChangeTime}
          className="press ml-auto inline-flex min-h-touch items-center rounded-md px-3 text-sm font-semibold text-accent disabled:opacity-50"
        >
          {t('steps.change')}
        </button>
      </div>

      <h2 className="mt-5 text-lg font-bold">{t('steps.step_details')}</h2>

      <form
        ref={form}
        className="contents"
        onSubmit={(e) => {
          e.preventDefault();
          handleSubmit();
        }}
        noValidate
      >
        {/* name (required) */}
        <label className="mt-3 block">
          <span className="mb-2 block text-xs uppercase tracking-wide text-secondary">
            {t('form.name')}
          </span>
          <input
            type="text"
            autoComplete="name"
            dir="auto"
            value={name}
            disabled={submitting}
            required
            aria-required="true"
            onChange={(e) => {
              setName(e.target.value);
              setServerErr((s) => ({ ...s, name: undefined }));
            }}
            onBlur={() => setBlurred((b) => ({ ...b, name: true }))}
            aria-label={t('form.name')}
            aria-invalid={!!nameError}
            className={`min-h-14 w-full rounded-lg border bg-surface-raised px-4 text-primary outline-none ${
              nameError ? 'border-error' : 'border-border-strong'
            }`}
          />
          {nameError && (
            <span
              role="alert"
              data-answer={serverErr.name}
              className="mt-1.5 flex items-start gap-1.5 text-xs text-error"
            >
              <AlertTriangle className="mt-px h-4 w-4 shrink-0" aria-hidden />
              {t(`form.${nameError}`)}
            </span>
          )}
        </label>

        {/* phone */}
        <label className="mt-4 block">
          <span className="mb-2 block text-xs uppercase tracking-wide text-secondary">
            {t('form.phone')}
          </span>
          <div
            className={`flex min-h-14 w-full flex-wrap items-center gap-2 rounded-lg border bg-surface-raised px-4 ${
              phoneMessage
                ? 'border-error'
                : 'border-border-strong'
            }`}
          >
            <span className="border-r border-border-strong pr-2 text-primary">
              +994
            </span>
            <span className="grid flex-auto">
              {/* as wide as a whole number: without the room for it «+994» goes above */}
              <span aria-hidden="true" className="invisible whitespace-nowrap pr-1 [grid-area:1/1]">
                00 000-00-00
              </span>
              <input
                type="tel"
                inputMode="tel"
                autoComplete="tel-national"
                placeholder={t('form.phone_placeholder')}
                value={maskNational(national)}
                disabled={submitting}
                required
                aria-required="true"
                onPaste={(e) => {
                  const text = e.clipboardData.getData('text');
                  if (text.length < 2) return; // the same as typed
                  e.preventDefault();
                  const input = e.currentTarget;
                  const from = input.selectionStart ?? input.value.length;
                  const to = input.selectionEnd ?? from;
                  editPhone(
                    input,
                    input.value.slice(0, from) + text + input.value.slice(to),
                    from + text.length,
                    text,
                  );
                }}
                onChange={(e) => {
                  const input = e.target;
                  const { data, inputType } = e.nativeEvent as InputEvent;
                  editPhone(
                    input,
                    input.value,
                    input.selectionStart ?? input.value.length,
                    // A keyboard's clipboard chip inserts without a paste event;
                    // autofill sets the whole value, its event has no type.
                    data ?? (inputType ? '' : input.value),
                    inputType === 'deleteContentForward',
                  );
                }}
                onBlur={() => setBlurred((b) => ({ ...b, phone: true }))}
                aria-label={t('form.phone')}
                aria-invalid={!!phoneError}
                className="min-h-[54px] w-0 min-w-full bg-transparent text-primary outline-none [grid-area:1/1]"
              />
            </span>
          </div>
          {phoneMessage && (
            <span
              role="alert"
              data-answer={serverErr.phone}
              className="mt-1.5 flex items-start gap-1.5 text-xs text-error"
            >
              <AlertTriangle className="mt-px h-4 w-4 shrink-0" aria-hidden />
              {t(`form.${phoneMessage}`)}
            </span>
          )}
        </label>

        {/* honeypot — off-screen, not announced, not tabbable */}
        <div
          aria-hidden="true"
          style={{
            position: 'absolute',
            left: '-9999px',
            width: '1px',
            height: '1px',
            overflow: 'hidden',
          }}
        >
          <label>
            Website
            <input
              type="text"
              name="website"
              tabIndex={-1}
              autoComplete="off"
              value={website}
              onChange={(e) => setWebsite(e.target.value)}
            />
          </label>
        </div>

        {/* consent */}
        <button
          type="button"
          role="checkbox"
          aria-checked={consent}
          disabled={submitting}
          // The field error shown on blur moves the consent down. The focus moves
          // on click, not on press, so the tap still lands here (TECH-142).
          onMouseDown={(e) => e.preventDefault()}
          onClick={(e) => {
            e.currentTarget.focus();
            setConsent((v) => !v);
          }}
          className={`press mt-4 flex w-full items-start gap-3 rounded-lg border p-3 text-left disabled:opacity-50 ${
            consent
              ? 'border-border-focus bg-accent-subtle'
              : 'border-border-default'
          }`}
        >
          <span
            className={`mt-px grid h-6 w-6 shrink-0 place-items-center rounded-sm border-2 ${
              consent
                ? 'border-accent-fill bg-accent-fill text-on-accent'
                : showErrors && errors.consent
                  ? 'border-error'
                  : 'border-border-strong'
            }`}
          >
            {consent && <Check className="h-4 w-4" strokeWidth={3} aria-hidden />}
          </span>
          <span className="min-w-0 text-[13px]">
            {t('form.consent')}{' '}
            <a
              // A link has no `disabled`; without an address it does not open.
              href={submitting ? undefined : `/${locale}/legal/privacy`}
              target="_blank"
              rel="noopener noreferrer"
              className="text-accent underline underline-offset-2"
              onClick={(e) => {
                e.stopPropagation();
                e.currentTarget.focus();
              }}
            >
              {t.rich('form.consent_link', { w: longWord })}
            </a>
          </span>
        </button>
        {showErrors && errors.consent && (
          <span
            role="alert"
            className="flex items-start gap-1.5 text-xs text-error"
          >
            <AlertTriangle className="mt-px h-4 w-4 shrink-0" aria-hidden />
            {t('form.err_consent')}
          </span>
        )}

        {captchaRequired && (
          <TurnstileWidget
            onToken={setCaptchaToken}
            resetToken={captchaResetToken}
          />
        )}

        {/* banners */}
        {banner === 'captcha_failed' && (
          <Banner icon="alert" text={t('errors.captcha_failed')} />
        )}
        {banner === 'limit' && (
          <Banner icon="alert" text={t('errors.limit_generic')} />
        )}
        {banner === 'maybe_booked' && (
          <Banner icon="alert" text={t('errors.maybe_booked')} />
        )}
        {banner === 'unavailable' && (
          <Banner icon="alert" text={t('errors.unavailable')} />
        )}
        {banner === 'rejected' && (
          <Banner icon="alert" text={t('errors.rejected')} />
        )}
        {banner === 'check_fields' && (
          <Banner icon="alert" text={t('errors.check_fields')} />
        )}
        {banner === 'network' && (
          <Banner icon="wifi" text={t('errors.error_generic')} />
        )}
        {banner === 'offline' && (
          <Banner icon="wifi" text={t('errors.offline')} />
        )}

        <ActionBar
          summary={`${formatLongDate(date, locale)}${DOT}${slot.localTime}`}
          price={formatMoney(service.priceAmount)}
          hint={hint}
        >
          <button
            type="submit"
            disabled={ctaDisabled}
            aria-busy={submitting}
            className={ctaClass(ctaDisabled && !submitting)}
          >
            {submitting ? (
              <span
                aria-hidden="true"
                className="h-5 w-5 animate-spin rounded-full border-2 border-on-accent border-r-transparent"
              />
            ) : (
              ctaLabel
            )}
          </button>
        </ActionBar>
      </form>
    </div>
  );
}

/** Scrolls a message between the sticky header and the bottom bar, if it is not there. */
export function bringIntoView(message: Element, bar: Element) {
  const { top, bottom } = message.getBoundingClientRect();
  const from = document.querySelector('header')?.getBoundingClientRect().bottom ?? 0;
  const to = bar.getBoundingClientRect().top;
  if (top >= from && bottom <= to) return;
  // 24 px above the bar, as at the end of the page; a message that does not fit
  // starts at its first line
  const toFirstLine = top - from;
  window.scrollBy(0, top < from ? toFirstLine : Math.min(toFirstLine, bottom - to + 24));
}

export function Banner({ icon, text }: { icon: 'alert' | 'wifi'; text: string }) {
  return (
    <div
      role="alert"
      data-answer
      className="mt-3 flex items-start gap-3 rounded-lg border border-error bg-error-subtle p-4"
    >
      {icon === 'wifi' ? (
        <WifiOff className="mt-px h-5 w-5 shrink-0 text-error" aria-hidden />
      ) : (
        <AlertTriangle className="mt-px h-5 w-5 shrink-0 text-error" aria-hidden />
      )}
      <span className="text-[13px]">{text}</span>
    </div>
  );
}
