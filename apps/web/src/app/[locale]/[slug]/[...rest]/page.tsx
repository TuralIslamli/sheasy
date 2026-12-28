import { notFound } from 'next/navigation';

export { generateMetadata } from '../../not-found';

// Per-request render: only then the scripts get the CSP nonce (as in legal/[doc]).
export const dynamic = 'force-dynamic';

/** Any deeper address without a page: the localized 404 (TECH-142). */
export default function UnknownPage(): never {
  notFound();
}
