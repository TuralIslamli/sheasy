#!/usr/bin/env python3
"""Builds index.html of the FB-16 «+» button prototype.

Run from repo root:  python3 -I docs/design/prototypes/mobile-fab-linza/build.py
Colours / sizes come from packages/design-tokens/tokens.json; the group `fab` becomes --fab-* variables here.
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "_lib"))
from tokens import T, build_page, flat, shadow  # noqa: E402

LIB = HERE.parent / "_lib"
F = T["fab"]


def rules(sel, node):
    return sel + " { " + " ".join(f"--fab-{k}: {v};" for k, v in flat(node).items()) + " }"


def shadows(theme):
    return {k: {"$value": shadow(F["shadow"][theme][k]["$value"])} for k in ("rest", "pressed")}


css = [rules(":root", {"gloss": F["gloss"], "press": {"$value": f'{F["motion"]["press"]["$value"]}ms'}, "scale": F["motion"]["pressScale"],
                       **{k: {"$value": f'{v["$value"]}px'} for k, v in F["size"].items() if k[0] != "$"}})]
for th in ("light", "dark"):
    ring = {**F["ring"][th], "inset": {"$value": f'{F["ring"][th]["inset"]["$value"]}px'}}
    css.append(rules(f'[data-theme="{th}"]', {"ring": ring, "shadow": shadows(th)}))
for plan in ("free", "pro"):
    css.append(rules(f".fab.{plan}", F[plan]))
gen = HERE / ".fab-vars.css"
gen.write_text("\n".join(css), encoding="utf-8")
try:
    build_page(HERE / "index.html", "Sheasy · FB-16 · Кнопка «+» «Linza»", [LIB / "base.css", gen, HERE / "fab.css"], [LIB / "base.js", HERE / "screens.js"])
finally:
    gen.unlink()
