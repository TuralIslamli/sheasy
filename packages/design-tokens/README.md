# Design Tokens

Source of truth for Sheasy UI tokens (colors, gradient, typography, spacing, radius, shadow, size).

- `tokens.json` — tokens v1 (E0-08, 28.11.2026). Based on D-26, D-27, current Flutter theme code and the Figma export.
- `scripts/contrast.py` — WCAG contrast check of key pairs, reads `tokens.json`:
  `python3 -I packages/design-tokens/scripts/contrast.py`
- Description, usage rules, contrast table and code diffs: `docs/design/tokens.md`.

Generated outputs (not yet generated, see `docs/design/tokens.md` §3):

- `output/tokens.dart`
- `output/tokens.css`
