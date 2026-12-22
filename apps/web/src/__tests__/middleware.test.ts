/** @jest-environment node */
import { NextRequest } from 'next/server';
import { middleware } from '../middleware';

const run = (path: string) =>
  middleware(new NextRequest(`https://sheasy.az${path}`, { headers: { 'accept-language': 'ru' } }));

describe('middleware: a path with a raw % (TECH-45)', () => {
  it.each([
    ['/az/abc%', '/az/_'],
    ['/en/%E0%A4%A', '/en/_'],
    ['/abc%', '/ru/_'],
  ])('%s is served as the not-found slug %s', (path, target) => {
    const res = run(path);
    expect(new URL(res.headers.get('x-middleware-rewrite')!).pathname).toBe(target);
    expect(res.headers.get('Content-Security-Policy')).toContain('nonce-');
  });

  it('leaves a decodable slug alone', () => {
    const res = run('/az/aynur-nails');
    expect(res.headers.get('x-middleware-rewrite')).toBeNull();
    expect(res.headers.get('x-middleware-next')).toBe('1');
  });
});

it.each([
  ['/az/aynur-nails', 'az'],
  ['/en/abc%', 'en'],
  ['/abc%', 'ru'],
])('%s passes the page language to next-intl: %s (404 title, TECH-62)', (path, locale) => {
  expect(run(path).headers.get('x-middleware-request-x-next-intl-locale')).toBe(locale);
});
