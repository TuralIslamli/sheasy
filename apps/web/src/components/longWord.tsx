import type { ReactNode } from 'react';

/** A long word of our own: moves to the next line whole, splits at its soft
 *  hyphen only when it is wider than the line (TECH-142). */
export const longWord = (chunks: ReactNode) => (
  <span className="inline-block max-w-full [text-decoration:inherit]">{chunks}</span>
);
