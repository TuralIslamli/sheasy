#!/usr/bin/env python3
"""Builds index.html of the UI-21 sign-in variants prototype.

Run from repo root:  python3 -I docs/design/prototypes/mobile-r1-signin/build.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
build_page(HERE / "index.html", "Sheasy · UI-21 Sign-in — variants A/B/C", [LIB / "base.css", HERE / "signin.css"], [LIB / "base.js", HERE / "screens.js"])
