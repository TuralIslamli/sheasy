import { fileURLToPath } from 'node:url';
import createNextIntlPlugin from 'next-intl/plugin';

const withNextIntl = createNextIntlPlugin('./src/i18n/request.ts');

/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  poweredByHeader: false,
  webpack(config, { isServer, webpack }) {
    if (!isServer) {
      // About 4 kB gzip of the ICU parser that our messages do not use (TECH-167).
      config.plugins.push(
        new webpack.NormalModuleReplacementPlugin(
          /^(@formatjs\/icu-skeleton-parser|\.\/date-time-pattern-generator)$/,
          fileURLToPath(new URL('./src/i18n/no-skeletons.mjs', import.meta.url)),
        ),
      );
    }
    return config;
  },
};

export default withNextIntl(nextConfig);
