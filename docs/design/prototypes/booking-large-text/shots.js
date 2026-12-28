// node shots.js <out dir>: checks every width x language x text size, then writes the pictures for review.
const { chromium } = require('playwright');
const out = process.argv[2], page0 = 'file://' + __dirname + '/index.html?demo=0&';
const measure = () => {
  const W = document.documentElement.clientWidth, bad = [];
  if (document.documentElement.scrollWidth > W) bad.push('page +' + (document.documentElement.scrollWidth - W));
  const w = document.createTreeWalker(document.querySelector('main'), NodeFilter.SHOW_TEXT);
  for (let t; (t = w.nextNode()); ) {
    if (!t.data.trim()) continue;
    if (t.parentElement.closest('[data-fixed]')) continue;
    const el = t.parentElement, r = document.createRange(); r.selectNodeContents(t);
    const box = el.closest('[data-ellipsis]') ? null : el.closest('button, a, dl, .rounded-lg'), scroll = el.closest('[data-scroll]');
    for (const c of box || scroll ? [...r.getClientRects()] : []) {
      const b = box.getBoundingClientRect();
      if (c.left < b.left - 0.5 || c.right > b.right + 0.5 || c.top < b.top - 0.5 || c.bottom > b.bottom + 0.5) { bad.push('out: ' + t.data.trim()); break; }
    }
    if (!scroll && !el.closest('[data-ellipsis]') && [...r.getClientRects()].some((c) => c.left < 0 || c.right > W + 0.5)) bad.push('screen: ' + t.data.trim());
    for (let a = el; a && a.tagName !== 'MAIN'; a = a.parentElement)
      if (!a.closest('[data-ellipsis]') && !a.matches('[data-scroll]') && a.scrollWidth > a.clientWidth + 1 && getComputedStyle(a).overflowX !== 'visible') { bad.push('cut: ' + t.data.trim()); break; }
  }
  for (const b of document.querySelectorAll('button')) { const r = b.getBoundingClientRect(); if (r.width < 43.9 || r.height < 43.9) bad.push('small: ' + b.textContent.trim()); }
  const ph = document.querySelector('[data-phone]');
  if (ph && ph.scrollWidth > ph.clientWidth) bad.push('phone ' + ph.scrollWidth + '/' + ph.clientWidth);
  const tiles = [...document.querySelectorAll('[data-tile]')].map((e) => e.getBoundingClientRect());
  const size = [...new Set(tiles.map((r) => r.width.toFixed(1) + 'x' + r.height.toFixed(1)))].join(' ');
  const whole = tiles.filter((r) => r.left >= 0 && r.right <= W).length;
  if (new Set([...document.querySelectorAll('[data-day]')].map((e) => Math.round(e.getBoundingClientRect().top))).size > 1) bad.push('day numbers not aligned');
  const sw = document.querySelector('[data-switch]')?.getBoundingClientRect(), pr = document.querySelector('[data-progress]')?.getBoundingClientRect();
  if (sw && pr.top - sw.bottom < (sw.top > 40 ? 8 : 6)) bad.push('switch near progress ' + (pr.top - sw.bottom));
  const wm = document.querySelector('[data-wordmark]')?.getBoundingClientRect(), top = document.querySelector('[data-top]')?.getBoundingClientRect();
  if (wm && top.left - wm.right < 8) bad.push('switch near wordmark ' + (top.left - wm.right));
  const c = document.querySelector('[data-counter]'); if (c && c.getClientRects()[0].height > 1.6 * parseFloat(getComputedStyle(c).lineHeight) * (document.documentElement.style.textSizeAdjust ? parseFloat(document.documentElement.style.textSizeAdjust) / 100 : 1)) bad.push('counter split');
  const rows = [...document.querySelectorAll('dl > div')].map((d) => d.children[1].getBoundingClientRect().top >= d.children[0].getBoundingClientRect().bottom - 1);
  if (new Set(rows).size > 1) bad.push('rows mixed');
  const k = +new URLSearchParams(location.search).get('scale');
  if (rows.length && (k === 1 && rows[0] || k === 2 && !rows[0])) bad.push('rows on the wrong side');
  const h = (s) => Math.round(document.querySelector(s)?.getBoundingClientRect().height || 0);
  const V = innerHeight, seen = V - Math.max(0, document.querySelector('[data-bar]')?.getBoundingClientRect().top ?? V);
  if (seen > V * 0.4 + 1) bad.push('bar covers ' + Math.round(seen));
  window.scrollTo(0, 1e6);
  if (document.querySelector('[data-bar]')?.getBoundingClientRect().bottom > V + 0.5) bad.push('bar end hidden');
  const last = document.querySelector('[data-last]'), bar = document.querySelector('[data-bar]');
  if (last && last.getBoundingClientRect().bottom > bar.getBoundingClientRect().top + 0.5) bad.push('covered');
  window.scrollTo(0, 0);
  return { bad: [...new Set(bad)], tile: size && size + ' whole:' + whole, header: h('header'), avatar: (() => { const h = document.querySelector('header .flex-wrap.h-9'), a = h?.querySelector('[data-fixed]'); return h ? a.getBoundingClientRect().top < h.getBoundingClientRect().bottom : ''; })(), bar: h('[data-bar]') + '/' + Math.round(seen) };
};
(async () => {
  const b = await chromium.launch();
  const ctx = (width, scheme = 'light') => b.newContext({ viewport: { width, height: 568 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, colorScheme: scheme });
  let fails = 0;
  const was = process.argv[3] === 'was' ? '&was=1' : '';
  for (const by of ['adjust', 'double']) for (const width of [320, 360, 375, 390, 430, 440]) {
    const c = await ctx(width), p = await c.newPage();
    for (const s of ['step=1', 'step=1&name=beauty_studio_baku_center', 'step=2', 'step=2&err=1', 'step=3', 'step=3&empty=1', 'step=done', 'step=done&name=beauty_studio_baku_center']) for (const lang of ['az', 'ru', 'en']) for (const scale of [1, 2]) {
      await p.goto(`${page0}${s}&lang=${lang}&scale=${scale}&by=${by}${was}`);
      const m = await p.evaluate(measure);
      if (m.bad.length) fails++;
      if (m.bad.length || (by === 'adjust' && scale === 2) || (m.tile && scale === 1 && !m.tile.startsWith('60.0x76.0 ')))
        console.log(by, width, s, lang, scale * 100, m.tile || '', 'header', m.header, 'avatar', m.avatar, 'bar', m.bar, m.bad.join(' | '));
    }
    await c.close();
  }
  console.log('failed views:', fails, 'of 576');
  if (!out || was) return b.close();
  const shot = async (width, s, lang, scale, scheme, full) => {
    const c = await ctx(width, scheme), p = await c.newPage();
    await p.goto(`${page0}${s}&lang=${lang}&scale=${scale}&by=adjust`);
    if (full) await p.setViewportSize({ width, height: await p.evaluate(() => document.documentElement.scrollHeight) });
    const name = s.replace('step=done', 'confirmation').replace('step=', 'step').replace('&empty=1', '-empty').replace('&was=1', '-now');
    await p.screenshot({ path: `${out}/${name}-${width}-${lang}-${scale * 100}${scheme === 'dark' ? '-dark' : ''}.png` });
    await c.close();
  };
  for (const w of [320, 375]) for (const l of ['az', 'ru', 'en']) {
    for (const k of [1, 2]) await shot(w, 'step=2', l, k, 'light', true);
    await shot(w, 'step=3', l, 2, 'light', true);
    await shot(w, 'step=done', l, 2, 'light', true);
  }
  await shot(320, 'step=2&was=1', 'ru', 2, 'light', true);
  for (const s of ['step=2', 'step=3', 'step=done']) await shot(320, s, 'az', 2, 'dark', true);
  await shot(320, 'step=3&empty=1', 'az', 2, 'light', false);
  await b.close();
})();
