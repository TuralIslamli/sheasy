import type { ReactNode } from 'react';

// The locale layout (src/app/[locale]/layout.tsx) renders <html> and <body>
// so it can set the correct lang attribute. This root layout is a pass-through
// required by the App Router.
export default function RootLayout({ children }: { children: ReactNode }) {
  return children;
}
