#!/usr/bin/env python3
"""Screenshots of every state and the icon contrast, measured on rendered pixels under the icon (worst pixel). Run after build.py from repo root:
  python3 -I docs/design/prototypes/mobile-fab-linza/check_fab.py
PW_CHROMIUM=<path> if Playwright does not find its own browser. Fails on console errors, contrast < 4.5, a button other than 60x60."""
import io
import os
import sys
from pathlib import Path
from PIL import Image
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
OUT = HERE / "screenshots"
OUT.mkdir(exist_ok=True)
bad = []


def lum(c):
    f = [x / 255 / 12.92 if x / 255 <= .03928 else ((x / 255 + .055) / 1.055) ** 2.4 for x in c[:3]]
    return .2126 * f[0] + .7152 * f[1] + .0722 * f[2]


with sync_playwright() as p:
    b = p.chromium.launch(executable_path=os.environ.get("PW_CHROMIUM") or None)
    page = b.new_page(viewport={"width": 900, "height": 900}, device_scale_factor=2)
    page.on("console", lambda m: bad.append(m.text) if m.type == "error" else None)
    page.on("pageerror", lambda e: bad.append(str(e)))
    page.goto((HERE / "index.html").as_uri())
    for sc in page.evaluate("() => window.__proto.screens"):
        for st in sc["states"]:
            for th in ("light", "dark"):
                page.goto(f"{(HERE / 'index.html').as_uri()}?screen={sc['id']}&state={st}&theme={th}")
                page.wait_for_timeout(200)
                page.locator("#phone").screenshot(path=str(OUT / f"{sc['id']}_{st}_{th}.png"))
                btn = page.locator("button.linza")
                box = btn.bounding_box()
                if (round(box["width"]), round(box["height"])) != (60, 60):
                    bad.append((sc["id"], st, th, box))
                if sc["id"].startswith("inset") and st != "before":  # TECH-121: label clear of the inset, button 18 above the bar
                    n = int(sc["id"][5:])
                    m = page.evaluate('''() => { const r = (q) => document.querySelector(q).getBoundingClientRect(), p = r('#phone');
                      return [r('.nav').height, p.bottom - r('.nav .item.active span').bottom, r('.nav').top + 1 - r('button.linza').top]; }''')
                    if [round(v) for v in m] != [62 + max(10, n), max(10, n), 18]:
                        bad.append((sc["id"], st, th, m))
                if sc["id"] != "w390":
                    continue
                clip = {k: round(box[k]) for k in ("x", "y", "width", "height")}
                icon = page.evaluate("() => getComputedStyle(document.querySelector('button.linza')).color.match(/\\d+/g).map(Number)")
                page.evaluate("document.querySelector('.linza svg').style.filter = 'none'")
                shot = lambda: Image.open(io.BytesIO(page.screenshot(clip=clip))).convert("RGB")
                on = shot()
                page.evaluate("document.getElementById('phone').classList.add('noicon')")
                off = shot()
                under = [off.getpixel((x, y)) for x in range(on.width) for y in range(on.height) if on.getpixel((x, y)) == tuple(icon) != off.getpixel((x, y))]
                li = lum(icon)
                r = min((max(li, lum(c)) + .05) / (min(li, lum(c)) + .05) for c in under)
                print(f"{st:12}{th:6} icon contrast {r:.2f}:1 ({len(under)} px)")
                if r < 4.5:
                    bad.append((st, th, r))
    b.close()
print("PROBLEMS:", bad)
sys.exit(bool(bad))
