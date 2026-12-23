# FB-16 · Central «+» button «Linza» — prototype

**Date:** 23.12.2026 · **Author:** Aleksandra · **Spec:** `specs/screens/C-bottom-bar-fab.md` · **Status:** look chosen by Tural 23.12.2026 (light: «Linza» with the metal bezel; dark: «Çərçivəsiz», no bezel). The Pro look is preliminary.

Open `index.html`. Demo panel: screen (width 390, width 320, close-up ×3), state, theme. Hold the button to press it.
URL: `?screen=w390|w320|x3&state=default|pressed|pro|pro-pressed&theme=light|dark` (`inset34|inset0|inset24|inset48` are described below; `x3` has `default` and `pro`, each shows rest and pressed side by side).

## States: what the code has

Read on `chore/acceptance-candidate-9` (`06319d8`): `core/navigation/sheasy_fab.dart`, `core/navigation/main_shell.dart`, `core/providers/plan_provider.dart`, every use of `SheasyFab` and `isProProvider`.

| State | In the code | Here |
|---|---|---|
| Rest | yes | drawn |
| Pressed | no visual change today; it is part of the chosen look | drawn |
| Pro (amber, `mic` icon) | yes, when `isProProvider` is true. Nothing in `lib/` sets it to true, so a master cannot see it now (D-25) | drawn, preliminary |
| Disabled, loading, with a badge, selected, long press | no | not drawn |

`docs/SHEASY_FLUTTER_SPEC.md` also describes a 2 s long press and a pulsing ring for Pro. The code has neither, so they are not drawn.

## TECH-121: bottom inset (proposed, waits for the PO)

Screens `inset34` (`after`, `before`, `message`, `end`), `inset0` (`after`, `message`, `end`), `inset24` and `inset48` (`after`); the last two are examples of Android gesture and three-button navigation. The Clients tab is open because its label is the one the home indicator covers most. Rules: spec, section «Bottom inset». The older screens `w390`, `w320` and `x3` keep the prototype bar of 92, they show the button only.

## Build and check (from repo root)

```
python3 -I docs/design/prototypes/mobile-fab-linza/build.py
python3 -I docs/design/prototypes/mobile-fab-linza/check_fab.py
```

`PW_CHROMIUM=<path>` if Playwright does not find its own browser. Values come from the group `fab` in `packages/design-tokens/tokens.json`.

23.12.2026: 38 views, 0 console errors, button 60 × 60 in all of them; bar height, label and button place are checked in every `inset*` view except `before`. Icon contrast, worst pixel, same in both themes: rest 4.72:1, pressed 5.91:1, Pro 7.17:1, Pro pressed 4.80:1. Screenshots: `screenshots/<screen>_<state>_<light|dark>.png`.
