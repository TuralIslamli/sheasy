'use client';

import { useEffect, useRef } from 'react';
import { TURNSTILE_SITE_KEY } from '@/lib/env';

declare global {
  interface Window {
    turnstile?: {
      render: (
        el: HTMLElement,
        opts: {
          sitekey: string;
          callback: (token: string) => void;
          'error-callback'?: () => void;
          'expired-callback'?: () => void;
        },
      ) => string;
      reset: (id?: string) => void;
    };
  }
}

const SCRIPT_SRC =
  'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

function ensureScript(): Promise<void> {
  if (typeof window === 'undefined') return Promise.resolve();
  if (window.turnstile) return Promise.resolve();
  const existing = document.querySelector<HTMLScriptElement>(
    `script[src="${SCRIPT_SRC}"]`,
  );
  if (existing) {
    return new Promise((resolve) =>
      existing.addEventListener('load', () => resolve(), { once: true }),
    );
  }
  return new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = SCRIPT_SRC;
    s.async = true;
    s.defer = true;
    s.onload = () => resolve();
    s.onerror = () => reject(new Error('turnstile_load_failed'));
    document.head.appendChild(s);
  });
}

/**
 * Cloudflare Turnstile — rendered only when captchaRequired=true, and only then
 * is the script loaded (no third-party request otherwise). `resetToken` forces
 * a re-render/reset after CAPTCHA_INVALID.
 */
export function TurnstileWidget({
  onToken,
  resetToken = 0,
}: {
  onToken: (token: string | null) => void;
  resetToken?: number;
}) {
  const containerRef = useRef<HTMLDivElement>(null);
  const widgetId = useRef<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    void ensureScript().then(() => {
      if (cancelled || !containerRef.current || !window.turnstile) return;
      if (widgetId.current !== null) {
        window.turnstile.reset(widgetId.current);
        onToken(null);
        return;
      }
      widgetId.current = window.turnstile.render(containerRef.current, {
        sitekey: TURNSTILE_SITE_KEY,
        callback: (token) => onToken(token),
        'error-callback': () => onToken(null),
        'expired-callback': () => onToken(null),
      });
    });
    return () => {
      cancelled = true;
    };
    // resetToken intentionally in deps to trigger reset.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [resetToken]);

  return <div ref={containerRef} className="mt-3 min-h-[65px]" />;
}
