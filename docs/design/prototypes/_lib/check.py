#!/usr/bin/env python3
"""Headless check of Sheasy R1 prototypes.

Usage (from repo root):
  python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/schedule/variant-a.html [...more.html]

For every file: opens every screen x state x theme (dark, light) in headless Chromium (Playwright),
fails on console errors / page errors, and runs two in-page audits on the phone frame only:
  * touch targets: every button / link / switch / checkbox / chip >= 44x44 (inline text links exempt, WCAG 2.5.8)
  * text contrast: WCAG AA (4.5:1, 3:1 for large text) against the effective background; gradients are
    checked against their lightest stop (#3B82F6); disabled / placeholder text is skipped (WCAG 1.4.3 exception).
Writes screenshots of the first (default) state of every screen, dark + light, to <folder>/screenshots/.
--states=<screen>[,<screen>] (before the files): only these screens, with a <screen>_<state>[_light].png for every state.
"""
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

AUDIT = r"""
() => {
  const phone = document.getElementById('phone');
  const out = { touch: [], contrast: [] };
  const vis = (el) => { const r = el.getBoundingClientRect(); const s = getComputedStyle(el);
    return r.width > 0 && r.height > 0 && s.visibility !== 'hidden' && s.display !== 'none' && parseFloat(s.opacity) > 0.05; };
  const pr = phone.getBoundingClientRect();
  const inPhone = (r) => r.bottom > pr.top + 47 && r.top < pr.bottom - 10 && r.right > pr.left && r.left < pr.right;
  const label = (el) => (el.getAttribute('aria-label') || el.textContent || el.className || el.tagName).trim().replace(/\s+/g, ' ').slice(0, 40);
  phone.querySelectorAll('button, a, [role=button], [role=switch], input, .chip, .check').forEach((el) => {
    if (!vis(el) || el.closest('[data-a11y-skip]') || el.classList.contains('linkbtn') || el.type === 'hidden') return;
    if (el.tagName === 'INPUT' && el.closest('.input')) return; // field box is the target
    if (el.closest('.wcol')) return;
    const r = el.getBoundingClientRect();
    if (!inPhone(r)) return;
    if (r.width < 43.5 || r.height < 43.5) out.touch.push(`${label(el)} ${Math.round(r.width)}x${Math.round(r.height)}`);
  });
  const parse = (c) => { const m = c.match(/rgba?\(([^)]+)\)/); if (!m) return null; const p = m[1].split(/[ ,\/]+/).filter(Boolean).map(Number);
    return [p[0], p[1], p[2], p.length > 3 ? p[3] : 1]; };
  const over = (f, b) => [0, 1, 2].map((i) => f[i] * f[3] + b[i] * (1 - f[3])).concat(1);
  const L = (c) => { const v = c.slice(0, 3).map((x) => { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); });
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; };
  const ratio = (a, b) => { const x = L(a), y = L(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); };
  function bgOf(el) {
    const stack = [];
    for (let e = el; e; e = e.parentElement) {
      const s = getComputedStyle(e);
      if (s.backgroundImage && s.backgroundImage.includes('gradient') && !e.classList.contains('hatch')) { stack.push([59, 130, 246, 1]); break; }
      const pb = getComputedStyle(e, '::before');
      if (pb.content !== 'none' && pb.position === 'absolute' && !e.classList.contains('d') && !e.classList.contains('wheel')) { const q = parse(pb.backgroundColor); if (q && q[3] >= 1) { stack.push(q); break; } }
      const c = parse(s.backgroundColor);
      if (c && c[3] > 0) { stack.push(c); if (c[3] >= 1) break; }
      if (e === phone) break;
    }
    let base = [255, 255, 255, 1];
    for (let i = stack.length - 1; i >= 0; i--) base = over(stack[i], base);
    return base;
  }
  const seen = new Set();
  phone.querySelectorAll('*').forEach((el) => {
    if (!vis(el) || el.closest('svg') || el.closest('.sk')) return;
    const own = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim());
    if (!own) return;
    if (el.closest('[disabled], .disabled, .off, .past, .dis, .loading, [aria-disabled=true], [data-a11y-skip]')) return;
    const r = el.getBoundingClientRect(); if (!inPhone(r)) return;
    const s = getComputedStyle(el);
    let fg = parse(s.color); if (!fg) return;
    const bg = bgOf(el);
    fg = over([fg[0], fg[1], fg[2], fg[3] * Math.min(1, parseFloat(s.opacity))], bg);
    const size = parseFloat(s.fontSize), w = parseInt(s.fontWeight, 10);
    const large = size >= 24 || (size >= 18.66 && w >= 700);
    const need = large ? 3 : 4.5, got = ratio(fg, bg);
    if (got + 0.005 < need) { const k = label(el) + got.toFixed(2); if (!seen.has(k)) { seen.add(k); out.contrast.push(`"${label(el)}" ${got.toFixed(2)}:1 (need ${need})`); } }
  });
  return out;
}
"""


def main(files):
    only = files.pop(0).split("=", 1)[1].split(",") if files[0].startswith("--states=") else []
    problems = 0
    with sync_playwright() as p:
        b = p.chromium.launch()
        for f in files:
            f = Path(f).resolve()
            shots = f.parent / "screenshots"
            shots.mkdir(exist_ok=True)
            tag = f.stem.replace("variant-", "").replace("index", "")
            page = b.new_page(viewport={"width": 900, "height": 900}, device_scale_factor=2)
            errors = []
            page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
            page.on("pageerror", lambda e: errors.append(str(e)))
            page.goto(f.as_uri())
            meta = page.evaluate("() => window.__proto.screens")
            n = 0
            for sc in meta:
                if only and sc["id"] not in only:
                    continue
                for st in sc["states"]:
                    for th in ("dark", "light"):
                        page.goto(f"{f.as_uri()}?screen={sc['id']}&state={st}&theme={th}")
                        page.wait_for_timeout(60)
                        n += 1
                        res = page.evaluate(AUDIT)
                        for kind in ("touch", "contrast"):
                            for item in res[kind]:
                                problems += 1
                                print(f"  [{kind}] {f.parent.name}/{f.name} {sc['id']}:{st}:{th} -> {item}")
                        if only or st == sc["states"][0]:
                            name = f"{(tag + '_') if tag else ''}{sc['id']}{('_' + st) if only else ''}{'_light' if th == 'light' else ''}.png"
                            page.locator("#phone").screenshot(path=str(shots / name))
            for e in errors:
                problems += 1
                print(f"  [error] {f.name}: {e}")
            print(f"{f.parent.name}/{f.name}: {n} views checked, {len(errors)} console errors")
            page.close()
        b.close()
    print("TOTAL PROBLEMS:", problems)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
