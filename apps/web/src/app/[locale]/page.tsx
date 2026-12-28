import LocaleNotFound from './not-found';

export { generateMetadata } from './not-found';

// Per-request render: only then the scripts get the CSP nonce (as in legal/[doc]).
export const dynamic = 'force-dynamic';

/** `/<locale>` without a master: the localized 404 (TECH-142). Rendered, not
 *  thrown with notFound(): a thrown one has an empty <body> without JavaScript.
 *  The status 404 is set by the middleware. */
export default LocaleNotFound;
