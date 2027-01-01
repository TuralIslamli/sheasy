import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Locale } from '@/i18n/config';

// Legal texts in the FB-02 rule 2 format (same files as the mobile app bundles).
// shortcut: web copy of apps/mobile/assets/legal/*.txt, keep in sync until one shared source exists.

export const LEGAL_DOCS = ['privacy', 'terms'] as const;
export type LegalDoc = (typeof LEGAL_DOCS)[number];

export function isLegalDoc(value: string): value is LegalDoc {
  return (LEGAL_DOCS as readonly string[]).includes(value);
}

export type LegalBlock = { kind: 'heading' | 'paragraph' | 'bullet'; text: string };

export interface LegalDocument {
  version: string;
  draft: boolean;
  blocks: LegalBlock[];
}

/** Header `@key value` lines, then `## ` heading / `- ` bullet / paragraph per line. */
export function parseLegal(source: string): LegalDocument {
  let version = '';
  let draft = false;
  let header = true;
  const blocks: LegalBlock[] = [];
  for (const line of source.split(/\r?\n/)) {
    if (header && line.startsWith('@')) {
      const i = line.indexOf(' ');
      const key = i < 0 ? line : line.slice(0, i);
      const value = i < 0 ? '' : line.slice(i + 1).trim();
      if (key === '@version') version = value;
      if (key === '@status' && value === 'draft') draft = true;
      continue;
    }
    header = false;
    if (line.trim() === '') continue;
    if (line.startsWith('## ')) blocks.push({ kind: 'heading', text: line.slice(3) });
    else if (line.startsWith('- ')) blocks.push({ kind: 'bullet', text: line.slice(2) });
    else blocks.push({ kind: 'paragraph', text: line });
  }
  return { version, draft, blocks };
}

/** Build-time read (SSG). */
export function readLegal(doc: LegalDoc, locale: Locale): LegalDocument {
  const file = join(process.cwd(), 'content', 'legal', `${doc}_${locale}.txt`);
  return parseLegal(readFileSync(file, 'utf8'));
}

/** `2026-12-01` → `01.12.2026` (FB-02 AC-S5). */
export function formatLegalVersion(version: string): string {
  const [y, m, d] = version.split('-');
  return d && m && y ? `${d}.${m}.${y}` : version;
}
