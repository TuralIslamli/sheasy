#!/usr/bin/env python3
"""Screenshots of every screen x state x theme of the AUD-07 pages (phone frame only, deviceScaleFactor 2).
Run from repo root after build.py:  python3 -I docs/design/prototypes/aud-22-12/shots.py
Writes screenshots/<page>_<screen>_<state>_<dark|light>.png. Fails on console errors.
"""
import os
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
PAGES = ["fab", "unclosed", "partial-day", "signin-email"]
out = HERE / "screenshots"
out.mkdir(exist_ok=True)
errors = []
with sync_playwright() as p:
    b = p.chromium.launch(executable_path=os.environ.get("PW_CHROMIUM") or None)  # PW_CHROMIUM: local Chromium if Playwright's own build is missing
    page = b.new_page(viewport={"width": 900, "height": 900}, device_scale_factor=2)
    page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
    page.on("pageerror", lambda e: errors.append(str(e)))
    n = 0
    for name in PAGES:
        f = (HERE / f"{name}.html").as_uri()
        page.goto(f)
        for sc in page.evaluate("() => window.__proto.screens"):
            for st in sc["states"]:
                for th in ("dark", "light"):
                    page.goto(f"{f}?screen={sc['id']}&state={st}&theme={th}")
                    page.wait_for_timeout(80)
                    suffix = "" if st == "default" else f"_{st}"
                    page.locator("#phone").screenshot(path=str(out / f"{name}_{sc['id']}{suffix}_{th}.png"))
                    n += 1
    b.close()
print(n, "screenshots;", len(errors), "console errors")
for e in errors:
    print("  [error]", e)
sys.exit(1 if errors else 0)
