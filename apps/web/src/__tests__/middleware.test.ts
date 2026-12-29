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

describe('a reserved address without a language (TECH-142)', () => {
  it.each([
    ['/legal', '/ru/legal'],
    ['/blog?x=1', '/ru/blog?x=1'],
    ['/pricing', '/ru/pricing'],
    ['/legal/privacy', '/ru/legal/privacy'],
    ['/Legal', '/ru/legal'],
  ])('%s → %s', (path, target) => {
    const res = run(path);
    expect(res.status).toBe(307);
    expect(res.headers.get('location')).toBe(`https://sheasy.az${target}`);
  });

  it('`/<locale>` alone answers 404, a deeper address leaves the status to its page', () => {
    expect(run('/ru').status).toBe(404);
    expect(run('/ru/aysel').status).toBe(200);
  });

  it('/az/legal/privacy is not redirected', () => {
    expect(run('/az/legal/privacy').headers.get('location')).toBeNull();
  });
});

describe('a link with capital letters (TECH-136)', () => {
  it.each([
    ['/Aysel', '/ru/aysel'],
    ['/az/Aysel?step=2', '/az/aysel?step=2'],
    ['/AZ/AYSEL', '/az/aysel'],
  ])('%s → %s in one redirect', (path, target) => {
    const res = run(path);
    expect(res.status).toBe(307);
    expect(res.headers.get('location')).toBe(`https://sheasy.az${target}`);
  });

  it('leaves percent-encoded paths alone', () => {
    expect(run('/az/%C6%8Fli').headers.get('location')).toBeNull();
  });
});
