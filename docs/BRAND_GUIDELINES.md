# sheasy — Brand Guidelines

**Version 1.0 | May 2026 | Two Anchors Logo System**

This is the brand source of truth. UI implementation details belong in `docs/SHEASY_FLUTTER_SPEC.md`, web details in `docs/SHEASY_WEB_SPEC.md`, and Figma delivery instructions in `docs/Design_agent_prompt.md`.

---

## 1. Brand Identity

**sheasy** — мобильное приложение для самозанятых специалистов (барберы, мастера маникюра, врачи, массажисты, тренеры) по управлению записями, финансами и клиентской базой.

### The Story Behind "Two Anchors"

Логотип sheasy — это буква **S** (первая буква названия) с двумя белыми точками на концах — якорями, фиксирующими начало и конец рабочего дня мастера. S напоминает поток записей, соединяющий разрозненные события дня в один управляемый маршрут. Две точки — это *где всё начинается* и *где заканчивается* работа.

---

## 2. Color Palette

### Primary Colors

| Name | Hex | RGB | Usage |
|------|-----|-----|-------|
| **Primary Blue** | `#1A56DB` | 26, 86, 219 | Main brand color, text on light |
| **Primary Blue Light** | `#3B82F6` | 59, 130, 246 | Gradient accent, secondary elements |
| **White** | `#FFFFFF` | 255, 255, 255 | Icons, text on blue, background |

### Gradients

**Primary Gradient** (icon background):
- From: `#1A56DB` (top-left)
- To: `#3B82F6` (bottom-right)
- Angle: 135° (diagonal)

### Supporting Colors

| Element | Color | Hex |
|---------|-------|-----|
| Text on white | `#111827` | Primary text |
| Secondary text | `#6B7280` | Muted/helper text |
| Borders | `#E5E7EB` | Light borders |
| Success/Done | `#10B981` | Completed appointments |
| Warning/Pending | `#F59E0B` | Awaiting action |
| Error/Cancelled | `#EF4444` | Cancelled records |

### Dark Mode

- **Background**: `#111827`
- **Surface**: `#1F2937`
- **Text**: `#F9FAFB`
- **Primary blue**: Same `#1A56DB` (works in both light and dark)

---

## 3. Typography

### Font Family

**Primary**: Inter, SF Pro Display, -apple-system, BlinkMacSystemFont, system-ui, sans-serif

**Fallback**: System fonts (for web, automatically scales)

### Font Weights & Sizes

| Usage | Weight | Size | Line Height |
|-------|--------|------|-------------|
| Logo/Wordmark | 700 (Bold) | 180px–200px | — |
| Headings (H1) | 700 | 28px | 1.2 |
| Headings (H2) | 600 | 22px | 1.3 |
| Body text | 400 | 16px | 1.6 |
| Small/captions | 400 | 13px | 1.5 |

---

## 4. Logo System

### Main Icon (App Icon)

- **Format**: SVG (scalable to any size)
- **Dimensions**: 1024×1024 px (source size)
- **Background**: Rounded square (corner radius: 22% = ~225px at 1024)
- **Gradient**: Blue gradient `#1A56DB` → `#3B82F6`
- **Line**: White S-curve stroke, weight 88px
- **Dots**: Two white circles (anchors), radius 68px at (720, 320) and (280, 700)

### Logo Variations

| Variant | File | Use Case |
|---------|------|----------|
| **Gradient** | `sheasy-two-anchors-icon.svg` | App Store, main branding |
| **Solid Blue** | `sheasy-two-anchors-solid.svg` | Favicon, monochrome print |
| **White Outline** | `sheasy-two-anchors-white.svg` | Dark backgrounds, overlays |
| **Horizontal** | `sheasy-two-anchors-horizontal.svg` | Website header, marketing |
| **Wordmark** | `sheasy-two-anchors-wordmark.svg` | Text-only logo |

### Minimum Size

- **Digital (web/app)**: 44×44 px (safe tap target)
- **Print**: 0.5 inches (12.7 mm)
- **Favicon**: 16×16 px minimum (use solid color version)

### Clear Space (Breathing Room)

Minimum distance from logo edge to other elements: **1/4 of logo height**

Example: If logo is 100px tall, leave 25px margin on all sides.

### Do's and Don'ts

✅ **DO:**
- Use the provided SVG files at any size (vector scales perfectly)
- Maintain aspect ratio when resizing
- Use white on dark, blue on light backgrounds
- Apply the gradient version for prominent placement
- Center the logo with proper spacing

❌ **DON'T:**
- Reshape, skew, or distort the logo
- Add drop shadows or effects
- Change the gradient colors
- Outline or border the logo unnecessarily
- Use the logo on similar-colored backgrounds (white on light, blue on blue)
- Place logo below minimum size guidelines

---

## 5. App Store & Platform Requirements

### iOS (App Store)

- **Primary Icon**: 1024×1024 px (required)
- **Variants Needed**:
  - 180×180 (3x for iPhone 6+, 7+, 8+ Plus)
  - 120×120 (2x for iPhone standard)
  - 60×60 (1x legacy)
  - 40×40, 29×29 (Settings icon)

### Android (Google Play)

- **Primary Icon**: 512×512 px (required)
- **Variants**:
  - 192×192 (xxxhdpi)
  - 144×144 (xxhdpi)
  - 96×96 (xhdpi)
  - 72×72 (hdpi)
  - 48×48 (mdpi)

### Web

- **Favicon**: 32×32, 16×16 px (use solid blue version `#1A56DB`)
- **Site header**: 80×80 to 180×180 px
- **Social sharing**: 1200×1200 px (og:image)

**SVG Scaling**: The provided SVG files scale perfectly from 16px to 2048px. No quality loss.

---

## 6. File Guide

### Available Files

```
sheasy-two-anchors-icon.svg          (1024×1024, gradient bg)
sheasy-two-anchors-solid.svg         (1024×1024, solid blue bg)
sheasy-two-anchors-white.svg         (1024×1024, white outline)
sheasy-two-anchors-horizontal.svg    (icon + wordmark)
sheasy-two-anchors-wordmark.svg      (text only + accent dots)
APP_STORE_SIZES.md                   (icon size reference guide)
```

### How to Export for Stores

1. **iOS App Icon**:
   - Open `sheasy-two-anchors-icon.svg` in Figma / Sketch
   - Export as PNG at 1024×1024
   - Upload to App Store Connect

2. **Android App Icon**:
   - Open SVG in Figma / Sketch
   - Export as PNG at 512×512
   - Place in `app/src/main/res/mipmap-xxxhdpi/`

3. **Web Favicon**:
   - Use `sheasy-two-anchors-solid.svg`
   - Export as PNG at 32×32 and 16×16
   - Add to HTML: `<link rel="icon" href="favicon.ico">`

4. **Website / Marketing**:
   - Use `sheasy-two-anchors-horizontal.svg` (SVG native)
   - Or export as PNG at 180px–360px wide

---

## 7. Usage Examples

### On Light Background
- Use **Gradient Icon** (default) or **Solid Blue**
- Text below or to the right in **Primary Blue** (#1A56DB)
- Clear space: 1/4 logo height on all sides

### On Dark Background
- Use **White Outline** version
- Text in white or light gray
- Same clear space guidelines

### Small Sizes (< 64px)
- Use **Solid Blue** version (gradient may look muddled at small scale)
- Ensure dots are still visible (minimum 44×44 for app icon)

### Print
- Use **Solid Blue** on white paper
- **White Outline** on dark/colored paper
- Minimum 0.5 inches (12.7mm)

---

## 8. Brand Voice & Tone

**Visual tone**: Minimalist, modern, professional yet friendly

**Characteristics**:
- Clean, uncluttered
- Geometric precision (the S curve, the dots as anchors)
- Trustworthy (strong blue)
- Accessible (high contrast white/blue)

The Two Anchors concept communicates:
- **Stability**: Anchors hold in place
- **Flow**: S-curve suggests movement/progress
- **Simplicity**: Two dots, one line (not overdesigned)
- **Clarity**: Works at 16px and 1024px equally well

---

## 9. Accessibility

### Color Contrast

- **Blue on White**: Ratio 4.5:1 ✓ (WCAG AA compliant)
- **White on Blue**: Ratio 9.3:1 ✓ (WCAG AAA compliant)
- **Blue on Light Gray**: Ratio 3.2:1 ✗ (avoid for small text)

### Icon Recognition

- Two-dot visual makes the logo unique and memorable
- S-curve is instantly recognizable as a letter
- No reliance on color alone (works in monochrome)

---

## 10. Evolution Notes

**Current version**: Two Anchors (P3 variant)
- S-curve with two endpoint dots
- Minimalist, iconic
- Strong letterform
- Suitable for all platforms

**Previous versions** (archived but not in use):
- Smooth S (original concept)
- Voice Wave
- Schedule Path (3 dots)
- [9 other concept variants]

→ Two Anchors selected for its clarity, premium feel, and universal platform compatibility.

---

## 11. Support & Variants

### Dark Mode
All files work in both light and dark mode. No separate dark-mode SVG needed — the colors auto-adapt:
- In light theme: blue primary color
- In dark theme: white or primary blue (both work)

### Future Expansion
If additional elements are needed (mascot, illustrations, patterns), ensure:
- Same color palette (#1A56DB, #3B82F6, white, grays)
- Similar geometric precision
- Clear typography pairing with Inter

---

**Questions or variants needed?** Refer to this guide or reach out to the design team.

**Last updated**: May 2026  
**Format**: SVG (vector, infinitely scalable)  
**License**: Internal use only  
**Contact**: design@sheasy.app

---

*sheasy — Making scheduling easy for self-employed professionals.*
