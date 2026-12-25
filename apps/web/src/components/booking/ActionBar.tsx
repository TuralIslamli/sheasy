import type { ReactNode } from 'react';
import { Info } from 'lucide-react';

/**
 * Bottom bar fixed above the browser chrome on steps 2–3 (FB-08): choice summary,
 * the 56 px CTA, and — while the CTA is disabled — a hint saying what is missing.
 * Parents add bottom padding so the bar never covers content.
 */
export function ActionBar({
  summary,
  price,
  hint,
  children,
}: {
  summary?: string;
  price?: string;
  hint?: string;
  children: ReactNode;
}) {
  return (
    <div className="fixed inset-x-0 bottom-0 z-40 border-t border-border-default bg-screen">
      <div className="mx-auto max-w-[480px] px-5 pb-[max(12px,env(safe-area-inset-bottom))] pt-3">
        {summary && (
          <div className="mb-2 flex items-baseline justify-between gap-2 text-sm">
            <span className="truncate font-medium">{summary}</span>
            {price && <span className="shrink-0 font-semibold">{price}</span>}
          </div>
        )}
        {children}
        {hint && (
          <p
            aria-live="polite"
            className="mt-2 flex items-center justify-center gap-1.5 text-xs text-secondary"
          >
            <Info className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            {hint}
          </p>
        )}
      </div>
    </div>
  );
}

/** Classes for the 56 px CTA inside ActionBar (enabled / disabled). */
export function ctaClass(disabled: boolean) {
  return `press flex min-h-14 w-full items-center justify-center gap-2 rounded-lg px-6 font-semibold ${
    disabled
      ? 'bg-surface-raised text-tertiary'
      : 'bg-accent-fill text-on-accent active:bg-accent-fill-pressed'
  }`;
}
