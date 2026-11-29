#!/usr/bin/env python3
"""Builds variant-a.html / variant-b.html of the «İş qrafiki» prototype (UI-24, UI-31).

Run from repo root:  python3 -I docs/design/prototypes/schedule/build.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
for v in ("A", "B"):
    build_page(HERE / f"variant-{v.lower()}.html", f"Sheasy · İş qrafiki (UI-24, UI-31) · variant {v}",
               [LIB / "base.css"], [LIB / "base.js", HERE / "screens.js"], preface=f'const VARIANT = "{v}";')
