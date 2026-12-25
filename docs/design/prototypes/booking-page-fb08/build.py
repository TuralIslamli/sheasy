#!/usr/bin/env python3
"""Builds variant-a/b/c.html of the booking page before/after prototype (FB-08).

Run from repo root:  python3 -I docs/design/prototypes/booking-page-fb08/build.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
build_page(HERE / "index.html", "Sheasy · Online qeyd səhifəsi (FB-08) · əvvəl / sonra",
           [LIB / "base.css", HERE / "fb08.css"], [LIB / "base.js", HERE / "screens.js"])
