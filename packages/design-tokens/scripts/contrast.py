#!/usr/bin/env python3
"""WCAG 2.x contrast check for Sheasy tokens.

Usage: python3 -I packages/design-tokens/scripts/contrast.py [path/to/tokens.json]
Prints a Markdown table. 8-digit hex (RRGGBBAA) is alpha-blended over the
background it sits on. Thresholds: 4.5 normal text, 3.0 large text / UI graphics.
"""
import json
import sys
from pathlib import Path

PATH = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "tokens.json"
T = json.loads(PATH.read_text(encoding="utf-8"))


def tok(ref):
    node = T
    for part in ref.split("."):
        node = node[part]
    return node["$value"]


def rgb(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)], (int(h[6:8], 16) / 255 if len(h) == 8 else 1.0)


def blend(fg, bg):
    (f, a), (b, _) = rgb(fg), rgb(bg)
    return "#" + "".join("%02X" % round(f[i] * a + b[i] * (1 - a)) for i in range(3))


def lum(h):
    c, _ = rgb(h)
    lin = [(v / 255) / 12.92 if v / 255 <= 0.03928 else (((v / 255) + 0.055) / 1.055) ** 2.4 for v in c]
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


def ratio(fg, bg):
    fg = blend(fg, bg)
    hi, lo = sorted((lum(fg), lum(bg)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def mix(a, b, t):
    (x, _), (y, _) = rgb(a), rgb(b)
    return "#" + "".join("%02X" % round(x[i] * (1 - t) + y[i] * t) for i in range(3))


# (label, fg ref or hex, bg ref or hex, kind) kind: text | large | ui
def pairs():
    out = []
    for th in ("dark", "light"):
        c = f"color.{th}"
        for bg in ("bg.screen", "bg.surface", "bg.surfaceRaised"):
            for fg in ("text.primary", "text.secondary", "text.tertiary", "text.accent",
                       "status.success", "status.warning", "status.error", "status.info"):
                out.append((th, f"{fg} / {bg}", f"{c}.{fg}", f"{c}.{bg}", "text"))
        out.append((th, "text.onAccent / accent.fill", f"{c}.text.onAccent", f"{c}.accent.fill", "text"))
        for bg in ("bg.screen", "bg.surface"):
            out.append((th, f"text.onAccentDisabled / accent.fillDisabled (on {bg[3:]})", f"{c}.text.onAccentDisabled",
                        blend(tok(f"{c}.accent.fillDisabled"), tok(f"{c}.{bg}")), "text"))
        out.append((th, "text.accent / bg.accentSubtle (on surface)", f"{c}.text.accent",
                    blend(tok(f"{c}.bg.accentSubtle"), tok(f"{c}.bg.surface")), "text"))
        for b in ("chart.bar", "chart.barSelected", "chart.barDimmed"):
            out.append((th, f"{b} / bg.surface", f"{c}.{b}", f"{c}.bg.surface", "ui"))
        out.append((th, "chart.axisLabel / bg.surface", f"{c}.chart.axisLabel", f"{c}.bg.surface", "text"))
        out.append((th, "border.strong / bg.surface", f"{c}.border.strong", f"{c}.bg.surface", "ui"))
    g0, g1 = [s["color"] for s in tok("gradient.brand")]
    for t in (0, 0.25, 0.5, 0.75, 1):
        out.append(("gradient", f"white / gradient.brand at t={t}", "#FFFFFF", mix(g0, g1, t), "text"))
    out.append(("gradient", "#DBEAFE (code blueLight) / gradient end", "#DBEAFE", g1, "text"))
    out.append(("fill", "white / statusFill.success", "#FFFFFF", "color.statusFill.success", "text"))
    out.append(("fill", "white / statusFill.error", "#FFFFFF", "color.statusFill.error", "text"))
    out.append(("fill", "white / #10B981 (old success fill)", "#FFFFFF", "#10B981", "text"))
    return out


def val(x):
    return x if x.startswith("#") else tok(x)


def main():
    print("| Тема | Пара (текст / фон) | FG | BG | Контраст | Обычный текст 4.5 | Крупный / графика 3.0 |")
    print("|---|---|---|---|---|---|---|")
    fails = 0
    for th, label, fg, bg, kind in pairs():
        f, b = val(fg), val(bg)
        b = blend(b, "#FFFFFF") if len(b) == 9 else b
        r = ratio(f, b)
        n = "✅" if r >= 4.5 else "❌"
        l = "✅" if r >= 3.0 else "❌"
        if kind == "ui":
            n = "—"
        if (kind == "text" and r < 4.5) or (kind == "ui" and r < 3):
            fails += 1
        print(f"| {th} | {label} | `{f}` | `{b}` | {r:.2f} | {n} | {l} |")
    print(f"\n<!-- pairs below target for their intended use: {fails} -->")


if __name__ == "__main__":
    main()
