import type { Metadata } from 'next';
import { notFound, permanentRedirect } from 'next/navigation';
import { getTranslations, setRequestLocale } from 'next-intl/server';
import { isLocale } from '@/i18n/config';
import { fetchPublicMaster } from '@/lib/api-server';
import { isReserved } from '@/lib/slug';
import { WEB_DOMAIN } from '@/lib/env-server';
import { generateMetadata as notFoundMetadata } from '../not-found';
import { BookingFlow } from '@/components/booking/BookingFlow';
import { UnavailablePage } from '@/components/booking/UnavailablePage';

interface PageParams {
  params: Promise<{ locale: string; slug: string }>;
}

export async function generateMetadata({
  params,
}: PageParams): Promise<Metadata> {
  const { locale, slug } = await params;
  // The browser applies this metadata after hydration, also on the 404 page.
  if (!isLocale(locale) || isReserved(slug)) return notFoundMetadata();

  const result = await fetchPublicMaster(slug);
  if (result.status === 'not_found') return notFoundMetadata();
  if (result.status !== 'ok' || !result.master.displayName) {
    return { title: 'Sheasy', robots: { index: false } };
  }

  const master = result.master;
  const t = await getTranslations({ locale, namespace: 'sectors' });
  const description = master.services.length
    ? master.services.map((s) => s.name).join(', ')
    : master.sectors.map((s) => t(s)).join(', ');

  const canonical = `https://${WEB_DOMAIN}/${locale}/${master.slug}`;
  // FSI…PDI isolate an RTL name so «— Sheasy» keeps its place (TECH-45).
  const title = `\u2068${master.displayName}\u2069 — Sheasy`;
  return {
    title,
    description,
    alternates: {
      canonical,
      languages: {
        az: `https://${WEB_DOMAIN}/az/${master.slug}`,
        ru: `https://${WEB_DOMAIN}/ru/${master.slug}`,
        en: `https://${WEB_DOMAIN}/en/${master.slug}`,
      },
    },
    openGraph: {
      title,
      description,
      url: canonical,
    },
  };
}

export default async function BookingPage({ params }: PageParams) {
  const { locale, slug } = await params;
  if (!isLocale(locale)) notFound();
  if (isReserved(slug)) notFound();
  setRequestLocale(locale);

  const result = await fetchPublicMaster(slug);

  if (result.status === 'not_found') notFound();
  if (result.status === 'rate_limited' || result.status === 'error') {
    // Friendly fallback rather than crashing, without the reason (Leyla F-1).
    return <UnavailablePage temporary />;
  }

  const master = result.master;

  // Old/historical slug → 308 to the current slug URL.
  if (master.slug !== slug) {
    permanentRedirect(`/${locale}/${master.slug}`);
  }

  if (!master.bookingAvailable) {
    return <UnavailablePage displayName={master.displayName} sectors={master.sectors} />;
  }

  return <BookingFlow master={master} />;
}
