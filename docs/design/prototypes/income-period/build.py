#!/usr/bin/env python3
"""Builds index.html of FB-17 «income for a period» (3 variants side by side).

Run from repo root:  python3 -I docs/design/prototypes/income-period/build.py
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
LIB = HERE.parent / "_lib"
sys.path.insert(0, str(LIB))
from tokens import build_page  # noqa: E402

build_page(HERE / "index.html", "Sheasy · Доход за период (FB-17)", [LIB / "base.css", HERE / "income.css"],
           [LIB / "base.js", HERE / "income.js"])
