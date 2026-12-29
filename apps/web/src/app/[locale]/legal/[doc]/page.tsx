import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getTranslations, setRequestLocale } from 'next-intl/server';
import { isLocale } from '@/i18n/config';
import { WEB_DOMAIN } from '@/lib/env-server';
import { isLegalDoc, readLegal } from '@/lib/legal';
import { generateMetadata as notFoundMetadata } from '../../not-found';
import { LegalDocumentView } from '@/components/LegalDocumentView';

interface PageParams {
  params: Promise<{ locale: string; doc: string }>;
}

// Per-request render, not SSG: the CSP nonce (middleware, D-48) only reaches
// dynamically rendered pages; prerendered inline scripts would be blocked and the
// page would never hydrate (LocaleSwitch dead). Unknown docs are 404 below.
export const dynamic = 'force-dynamic';

export async function generateMetadata({ params }: PageParams): Promise<Metadata> {
  const { locale, doc } = await params;
  if (!isLocale(locale) || !isLegalDoc(doc)) return notFoundMetadata();
  const t = await getTranslations({ locale, namespace: 'legal' });
  return {
    title: `${t.markup(doc, { w: (word) => word }).replace(/\u00AD/g, '')} — Sheasy`,
    alternates: {
      canonical: `https://${WEB_DOMAIN}/${locale}/legal/${doc}`,
      languages: {
        az: `https://${WEB_DOMAIN}/az/legal/${doc}`,
        ru: `https://${WEB_DOMAIN}/ru/legal/${doc}`,
        en: `https://${WEB_DOMAIN}/en/legal/${doc}`,
      },
    },
  };
}

export default async function LegalPage({ params }: PageParams) {
  const { locale, doc } = await params;
  if (!isLocale(locale) || !isLegalDoc(doc)) notFound();
  setRequestLocale(locale);
  return <LegalDocumentView doc={doc} document={readLegal(doc, locale)} />;
}
