# Audit (touch targets, WCAG AA contrast, console errors) of every variant x platform x screen x theme; writes screenshots/.
# Run from repo root: python3 -I docs/design/prototypes/mobile-r1-signin/check_variants.py
import sys; sys.path.insert(0,str(__import__('pathlib').Path(__file__).resolve().parent.parent/'_lib'))
from check import AUDIT
from pathlib import Path
from playwright.sync_api import sync_playwright
f=Path(__file__).resolve().parent/'index.html'; shots=f.parent/'screenshots'; shots.mkdir(exist_ok=True)
prob=0
with sync_playwright() as p:
  b=p.chromium.launch(); pg=b.new_page(viewport={"width":900,"height":900},device_scale_factor=2)
  errs=[]; pg.on("console",lambda m: errs.append(m.text) if m.type=="error" else None); pg.on("pageerror",lambda e: errs.append(str(e)))
  for v in "abc":
    for os_ in ("ios","android"):
      for sc in ("signin","email","code"):
        if os_=="android" and sc!="signin": continue
        for th in ("dark","light"):
          pg.goto(f"{f.as_uri()}?screen={sc}&state=default&theme={th}&v={v}&os={os_}"); pg.wait_for_timeout(300)
          r=pg.evaluate(AUDIT)
          for k in ("touch","contrast"):
            for it in r[k]: prob+=1; print(v,os_,sc,th,k,it)
          (os_=='ios') and pg.locator("#phone").screenshot(path=str(shots/f"{v}_{sc}{'_android' if os_=='android' else ''}{'_light' if th=='light' else ''}.png"))
  print("errors",set(errs)); print("problems",prob)
