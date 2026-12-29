// Read on the server only. Kept out of env.ts: `process.env.WEB_DOMAIN` in a file
// the browser gets brings a `process` polyfill with it (TECH-167).
export const WEB_DOMAIN = process.env.WEB_DOMAIN ?? 'sheasy.az';
