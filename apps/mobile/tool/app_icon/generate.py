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
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]  # apps/mobile
IOS = ROOT / "ios/Runner/Assets.xcassets"
ANDROID = ROOT / "android/app/src"

BLUE, BLUE_LIGHT, DEV_BAND, DEV_TEXT = "#1A56DB", "#3B82F6", "#F59E0B", "#111827"
MARK = """
  <path d="M 720 320 C 720 240, 280 240, 280 460 C 280 540, 720 540, 720 660 C 720 780, 280 780, 280 700"
    fill="none" stroke="#fff" stroke-width="88" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="720" cy="320" r="68" fill="#fff"/>
  <circle cx="280" cy="700" r="68" fill="#fff"/>"""
# Band below the mark (the mark ends at y≈790), so it never covers the anchors.
# Rects overshoot the 1024 square for the Android background layer (108dp, see background()).
DEV = f"""
  <rect x="-256" y="828" width="1536" height="452" fill="{DEV_BAND}"/>
  <text x="512" y="972" text-anchor="middle" font-family="Inter" font-weight="900"
    font-size="150" letter-spacing="12" fill="{DEV_TEXT}">DEV</text>"""


def svg(dev: bool, radius: int = 0, mark: bool = True, pad: int = 0) -> str:
    clip = f'clip-path="url(#c)"' if radius else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-pad} {-pad} {1024 + 2 * pad} {1024 + 2 * pad}">
  <defs><linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1024" y2="1024">
    <stop offset="0" stop-color="{BLUE}"/><stop offset="1" stop-color="{BLUE_LIGHT}"/>
  </linearGradient><clipPath id="c"><rect width="1024" height="1024" rx="{radius}"/></clipPath></defs>
  <g {clip}><rect x="-256" y="-256" width="1536" height="1536" fill="url(#g)"/>{MARK if mark else ""}{DEV if dev else ""}</g>
</svg>"""


def render(source: str, px: int) -> Image.Image:
    png = cairosvg.svg2png(bytestring=source.encode(), output_width=px, output_height=px)
    return Image.open(io.BytesIO(png)).convert("RGBA")


def ios(dev: bool) -> None:
    contents = (IOS / "AppIcon.appiconset/Contents.json").read_text()
    template = json.loads(contents)
    out = IOS / ("AppIcon-Dev.appiconset" if dev else "AppIcon.appiconset")
    out.mkdir(exist_ok=True)
    (out / "Contents.json").write_text(contents)
    master = render(svg(dev), 1024)  # square: iOS applies its own corner mask
    for image in template["images"]:
        px = round(float(image["size"].split("x")[0]) * int(image["scale"][0]))
        # RGB only: App Store rejects the 1024 icon with an alpha channel.
        master.resize((px, px), Image.LANCZOS).convert("RGB").save(out / image["filename"], optimize=True)


def android_legacy(dev: bool) -> None:
    # Pre-Android 8 launchers: brand rounded square with a 1/12 transparent margin.
    res = ANDROID / ("debug" if dev else "main") / "res"
    master = render(svg(dev, radius=225), 1024)
    for density, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        inner = round(px * 11 / 12)
        canvas = Image.new("RGBA", (px, px))
        canvas.alpha_composite(master.resize((inner, inner), Image.LANCZOS), ((px - inner) // 2,) * 2)
        folder = res / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        canvas.save(folder / "ic_launcher.png", optimize=True)


def android_dev_background() -> None:
    # Debug adaptive background: gradient + DEV band as a bitmap (vector drawables have no text).
    # 108dp layer = the 1024 icon square plus 256 on each side; 432 px = 108dp at xxxhdpi.
    folder = ANDROID / "debug/res/drawable-nodpi"
    folder.mkdir(parents=True, exist_ok=True)
    render(svg(True, mark=False, pad=256), 432).convert("RGB").save(folder / "ic_launcher_background_dev.png", optimize=True)


def preview() -> None:
    # Review sheet, not shipped: iOS sizes 29..180 (rounded like the iOS mask), then the adaptive
    # icon under a circle mask (the strictest launcher mask, 72dp visible of the 108dp layers).
    sizes = [29, 40, 60, 120, 180]
    sheet = Image.new("RGBA", (sum(s + 20 for s in sizes) + 220, 440), "#E5E7EB")
    for row, dev in enumerate([False, True]):
        x, y = 20, 20 + row * 220
        rounded = render(svg(dev, radius=225), 1024)
        for s in sizes:
            sheet.alpha_composite(rounded.resize((s, s), Image.LANCZOS), (x, y))
            x += s + 20
        adaptive = render(svg(dev, pad=256), 270).crop((45, 45, 225, 225))  # 108dp -> visible 72dp
        mask = Image.new("L", (180, 180))
        ImageDraw.Draw(mask).ellipse((0, 0, 179, 179), fill=255)
        sheet.paste(adaptive, (x + 20, y), mask)
    sheet.save(ROOT / "tool/app_icon/preview.png")


if __name__ == "__main__":
    for dev in (False, True):
        ios(dev)
        android_legacy(dev)
    android_dev_background()
    preview()
