#!/usr/bin/env python3
"""Builds the AUD-07 variant pages (Tural acceptance 22.12.2026).

Run from repo root:  python3 -I docs/design/prototypes/aud-22-12/build.py
Then screenshots:     python3 -I docs/design/prototypes/aud-22-12/shots.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
CSS = [LIB / "base.css", HERE / "aud.css"]
JS = [LIB / "base.js", HERE / "common.js"]
PAGES = [
    ("fab", "1. Кнопка SHEASY — 3 варианта", CSS, ["fab.js"]),
    ("unclosed", "2. Bağlanmamış qeydlər — 2 варианта", CSS, ["unclosed.js"]),
    ("partial-day", "3. Неполный день на дату — 2 варианта", CSS, ["partial-day.js"]),
    ("signin-email", "4. Вход: подсказка e-mail", [LIB / "base.css", HERE.parent / "mobile-r1-signin/signin.css", HERE / "aud.css"], ["signin-email.js"]),
]
for name, title, css, js in PAGES:
    build_page(HERE / f"{name}.html", f"Sheasy · AUD-07 · {title}", css, JS + [HERE / f for f in js])
