"""Generates the Sheasy app icon PNGs (FB-01) from the brand mark.

Mark: «Two Anchors», docs/BRAND_GUIDELINES.md §4 and docs/brand/sheasy-brand-kit.html.
The Android adaptive foreground/background/monochrome are hand-written vector XML in
android/app/src/main/res/drawable (same path data); this script makes only the PNGs.
Run from anywhere:  pip install cairosvg pillow && python3 apps/mobile/tool/app_icon/generate.py
"""
import io
import json
from pathlib import Path

import cairosvg
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]  # apps/mobile
IOS = ROOT / "ios/Runner/Assets.xcassets"
ANDROID = ROOT / "android/app/src"

BLUE, BLUE_LIGHT = "#1A56DB", "#3B82F6"  # TwoAnchorsPainter gradient
MARK = """
  <path d="M 720 320 C 720 240, 280 240, 280 460 C 280 540, 720 540, 720 660 C 720 780, 280 780, 280 700"
    fill="none" stroke="#fff" stroke-width="88" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="720" cy="320" r="68" fill="#fff"/>
  <circle cx="280" cy="700" r="68" fill="#fff"/>"""


def svg(radius: int = 0, mark: bool = True, pad: int = 0) -> str:
    clip = f'clip-path="url(#c)"' if radius else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-pad} {-pad} {1024 + 2 * pad} {1024 + 2 * pad}">
  <defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1024" y2="1024">
    <stop offset="0" stop-color="{BLUE}"/><stop offset="1" stop-color="{BLUE_LIGHT}"/>
  </linearGradient><clipPath id="c"><rect width="1024" height="1024" rx="{radius}"/></clipPath></defs>
  <g {clip}><rect x="-256" y="-256" width="1536" height="1536" fill="url(#g)"/>{MARK if mark else ""}</g>
</svg>"""


def render(source: str, px: int) -> Image.Image:
    png = cairosvg.svg2png(bytestring=source.encode(), output_width=px, output_height=px)
    return Image.open(io.BytesIO(png)).convert("RGBA")


def ios() -> None:
    contents = (IOS / "AppIcon.appiconset/Contents.json").read_text()
    template = json.loads(contents)
    out = IOS / "AppIcon.appiconset"
    master = render(svg(), 1024)  # square: iOS applies its own corner mask
    for image in template["images"]:
        px = round(float(image["size"].split("x")[0]) * int(image["scale"][0]))
        # RGB only: App Store rejects the 1024 icon with an alpha channel.
        master.resize((px, px), Image.LANCZOS).convert("RGB").save(out / image["filename"], optimize=True)


def android_legacy() -> None:
    # Pre-Android 8 launchers: brand rounded square with a 1/12 transparent margin.
    res = ANDROID / "main/res"
    master = render(svg(radius=225), 1024)
    for density, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        inner = round(px * 11 / 12)
        canvas = Image.new("RGBA", (px, px))
        canvas.alpha_composite(master.resize((inner, inner), Image.LANCZOS), ((px - inner) // 2,) * 2)
        folder = res / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        canvas.save(folder / "ic_launcher.png", optimize=True)


if __name__ == "__main__":
    # One icon for Debug («Sheasy Dev», D-103) and Release: no DEV variant.
    ios()
    android_legacy()
