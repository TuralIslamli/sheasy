import type { ReactNode } from 'react';
import { Info } from 'lucide-react';

/**
 * Bottom bar above the browser chrome on steps 2–3 (FB-08): choice summary,
 * the 56 px CTA, and — while the CTA is disabled — a hint saying what is missing.
 * The last block of <main> (a column as high as the window): it sticks to the
 * bottom and covers at most 40 % of the window, the rest of a taller bar appears
 * at the end of the page (TECH-142). Wrappers in between must be `contents`,
 * otherwise the bar cannot leave them. The line above it is drawn by
 * `border-image`, as wide as the window, without making the page wider.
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
    <>
      {/* the last thing above the bar does not touch it */}
      <div className="h-6" />
      <div className="sticky bottom-0 top-[60dvh] z-40 -mx-5 mt-auto border-t bg-screen px-5 pb-[max(12px,env(safe-area-inset-bottom))] pt-3 [border-image:linear-gradient(var(--border-default)_0_0)_1/1px_0_0/0_100vw]">
        {summary && (
          <div className="mb-2 flex flex-wrap items-baseline justify-between gap-2 text-sm">
            <span className="flex-[1_1_min-content] font-medium">{summary}</span>
            {price && <span className="ml-auto whitespace-nowrap font-semibold">{price}</span>}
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
    </>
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
