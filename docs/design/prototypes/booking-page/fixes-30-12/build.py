#!/usr/bin/env python3
"""Builds index.html of the booking-page fixes of 30.12.2026. Run from repo root:  python3 -I docs/design/prototypes/booking-page/fixes-30-12/build.py"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE.parents[1] / "_lib"))
from tokens import build_page  # noqa: E402

build_page(HERE / "index.html", "Sheasy · Страница записи, правки 30.12.2026", [HERE / "page.css"], [HERE / "policy.js", HERE / "page.js"])
