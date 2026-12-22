#!/usr/bin/env python3
"""Builds index.html of the mobile R1 prototype (UI-21 … UI-30).

Run from repo root:  python3 -I docs/design/prototypes/mobile-r1/build.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
build_page(HERE / "index.html", "Sheasy · Mobile R1 (UI-21…UI-30)", [LIB / "base.css", HERE / "small.css"], [LIB / "base.js", HERE / "screens.js"])
