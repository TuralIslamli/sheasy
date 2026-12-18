#!/usr/bin/env python3
"""Builds variant-a/b/c.html of the onboarding sector step prototype (FB-03).

Run from repo root:  python3 -I docs/design/prototypes/onboarding-sector/build.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
for v in ("A", "B", "C"):
    build_page(HERE / f"variant-{v.lower()}.html", f"Sheasy · İxtisasınız nədir? (FB-03) · variant {v}",
               [LIB / "base.css", HERE / "sector.css"], [LIB / "base.js", HERE / "screens.js"], preface=f'const VARIANT = "{v}";')
