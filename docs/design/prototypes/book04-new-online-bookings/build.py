#!/usr/bin/env python3
"""Builds index.html of the BOOK-04 variants (self-contained, no network).

Run from repo root:  python3 -I docs/design/prototypes/book04-new-online-bookings/build.py
Colours / sizes come from packages/design-tokens/tokens.json via ../_lib/tokens.py.
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import build_page  # noqa: E402

LIB = HERE.parent / "_lib"
out = HERE / "index.html"
build_page(out, "Sheasy · Новые онлайн-записи (BOOK-04)", [LIB / "base.css", HERE / "page.css"], [LIB / "base.js", HERE / "page.js"])
# Text size switch: every .t-* class grows with --ts, as MediaQuery.textScaler does.
html, n = re.subn(r"font-size:([\d.]+)px;line-height:([\d.]+)px;", r"font-size:calc(\1px * var(--ts, 1));line-height:calc(\2px * var(--ts, 1));", out.read_text(encoding="utf-8"))
assert n >= 15, n
out.write_text(html, encoding="utf-8")
