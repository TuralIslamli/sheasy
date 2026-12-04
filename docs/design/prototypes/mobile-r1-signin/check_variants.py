# Audit (touch targets, WCAG AA contrast, console errors) of every screen x state x platform x theme; writes screenshots/ (iOS, first state).
# Run from repo root: python3 -I docs/design/prototypes/mobile-r1-signin/check_variants.py
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "_lib"))
from check import AUDIT  # noqa: E402
from playwright.sync_api import sync_playwright

f = Path(__file__).resolve().parent / "index.html"
shots = f.parent / "screenshots"
shots.mkdir(exist_ok=True)
prob = n = 0
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": 900, "height": 900}, device_scale_factor=2)
    errs = []
    pg.on("console", lambda m: errs.append(m.text) if m.type == "error" else None)
    pg.on("pageerror", lambda e: errs.append(str(e)))
    pg.goto(f.as_uri())
    meta = pg.evaluate("() => window.__proto.screens")
    for sc in meta:
        for st in sc["states"]:
            for os_ in ("ios", "android"):
                for th in ("dark", "light"):
                    pg.goto(f"{f.as_uri()}?screen={sc['id']}&state={st}&theme={th}&os={os_}")
                    pg.wait_for_timeout(450)  # let the shake finish
                    n += 1
                    r = pg.evaluate(AUDIT)
                    for k in ("touch", "contrast"):
                        for it in r[k]:
                            prob += 1
                            print(sc["id"], st, os_, th, k, it)
                    if os_ == "ios":
                        pg.locator("#phone").screenshot(path=str(shots / f"{sc['id']}_{st}{'_light' if th == 'light' else ''}.png"))
    b.close()
print(f"{n} views, console errors: {sorted(set(errs))}, problems: {prob + len(errs)}")
sys.exit(1 if prob or errs else 0)
