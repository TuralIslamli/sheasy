import type { Metadata } from 'next';

export const metadata: Metadata = { title: 'Səhifə tapılmadı — Sheasy' };

// Global fallback 404: only addresses with a dot get here without a locale, the
// middleware skips them. Localized 404 lives in src/app/[locale]/not-found.tsx. This renders its own <html> because the
// root layout is a pass-through.
export default function RootNotFound() {
  return (
    <html lang="az">
      <body
        style={{
          fontFamily: 'system-ui, sans-serif',
          display: 'grid',
          placeItems: 'center',
          minHeight: '100vh',
          margin: 0,
        }}
      >
        <main style={{ textAlign: 'center', padding: 24 }}>
          <h1 style={{ fontSize: 18, fontWeight: 600 }}>Səhifə tapılmadı</h1>
          <p style={{ color: '#6b7280', fontSize: 13 }}>
            Linki yoxlayın və ya ustadan yenisini istəyin
          </p>
        </main>
      </body>
    </html>
  );
}
