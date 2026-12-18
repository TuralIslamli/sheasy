## 🎫 TASK: [FB-02] Mobile: Terms of Use and Privacy Policy as an in-app screen (offline, AZ/RU/EN)

Owner: **Ivan** (senior) · Complexity: **S** · QA: **Idrak** · Security review: not required (no new data, permissions or libraries; the sign-in change only narrows which versions are sent) · Author: Sergei · Created 2026-12-18 (D-104)

### Context
«İstifadə şərtləri» and «Məxfilik siyasəti» on the Sign-in screen and in Settings open `https://sheasy.az/{locale}/legal/{terms|privacy}`, and that page does not exist. Tural decided (D-104) that the app shows both documents on its own screen, with the text bundled in the app: it works offline, in the app language. The texts are a draft by Sergei, marked «Layihə» until a lawyer reviews them (Q-56).

### Figma reference
None (D-104 is a text screen). Visual source: existing Settings sub-screens (`AccountEmailScreen`: `Scaffold` + `AppBar` with the back arrow, `context.tokens`, `AppTextStyles`). node ID = <TO_FILL_FROM_FIGMA_MCP> — not needed for this task.

### Scope
- New screen `LegalDocumentScreen(doc: LegalDoc.terms | LegalDoc.privacy)`.
- 6 bundled text assets (2 documents × AZ/RU/EN) — draft texts are delivered with this spec.
- Entry points: `LegalAcceptLine` (Sign-in) and the Legal group in Settings push the screen instead of `launchUrl`.
- The versions sent on sign-in come from the app bundle, not from the server (Business rules 9–12).
- l10n: 2 new keys, 1 changed text.

### Screen states
- **Default:** `AppBar` with back arrow (`back`, «Geri») and title = `legal_terms` or `legal_privacy`; body scrolls: draft badge (only if the file has `@status draft`), version line, then sections.
- **Loading:** asset not yet read (one frame on a normal device) — empty body with a centred `CircularProgressIndicator`; no error state (assets are part of the build; their presence is a unit test, AC-T1).
- **Free / Pro:** no difference — the screen is the same for everybody and for signed-out users.
- **Light / dark:** tokens only (`bgScreen`, `textPrimary`, `textSecondary`, warning colours for the badge as in `AuthBanner(kind: warning)`).

### Components
| Component | Behaviour |
|---|---|
| `AppBar` | Back arrow pops the route (also system back / swipe back). Title from l10n, one line, ellipsis. |
| Draft badge | Shown only when the asset has `@status draft`. Pill with `legal_draft` text («Layihə» / «Черновик» / «Draft»), warning colours, at the top of the scroll content. |
| Version line | `legal_version` with the date from `@version` formatted `dd.MM.yyyy` (`2026-12-01` → `01.12.2026`), `textSecondary`, `bodySm`. |
| Section heading | Line starting with `## ` → text after the prefix, `AppTextStyles` title-small style, top spacing `AppSpace.s4`. |
| Paragraph | Any other non-empty line → `bodyMd`, `textPrimary`, bottom spacing `AppSpace.s2`. |
| Bullet | Line starting with `- ` → «•» + text with a hanging indent, `bodyMd`. |
| Scroll | `SingleChildScrollView` (or `ListView` of parsed blocks), horizontal padding `AppSpace.s4`, respects safe area and text scale up to 200 % without overflow. Text is selectable (`SelectionArea`). |

### Business rules
1. **Documents and files.** `apps/mobile/assets/legal/{doc}_{lang}.txt`, `doc ∈ {terms, privacy}`, `lang ∈ {az, ru, en}` — exactly 6 files, UTF-8. `pubspec.yaml` lists `assets/legal/` (done in this branch).
2. **File format** (no markdown library, no new dependency). Lines are read top to bottom:
   - Header: leading lines of the form `@key value`. Keys: `@version YYYY-MM-DD` (required), `@status draft` (optional). Header ends at the first line not starting with `@`. Unknown keys are ignored.
   - `## ` + text → section heading.
   - `- ` + text → bullet.
   - empty line → ignored.
   - any other line → paragraph (one line = one paragraph; no line wrapping in the file).
   - Placeholders in square brackets (`[support email]`) are shown as is.
3. **Language** = the app language: `Localizations.localeOf(context).languageCode` (Sign-in and Settings both). `az`, `ru`, `en` → that file; any other value → `az`. Changing the app language and reopening the screen shows the other file.
4. **Offline.** The screen makes no network request. It opens in airplane mode, signed in or signed out.
5. **Entry points.** Sign-in: tapping «İstifadə şərtləri» / «Məxfilik siyasəti» in `LegalAcceptLine` pushes the screen (`Navigator.push`, `MaterialPageRoute`); back returns to Sign-in with its state kept (entered nothing is lost; legal versions are not reloaded). Settings → Hüquqi → the same two rows push the screen. No other entry points in this task.
6. **No web link** is opened from the app for these documents (`launchUrl` with `/legal/` is removed from `legal_accept_line.dart` and `settings_screen.dart`; `LegalAcceptLine.legalUri` is removed).
7. **Draft mark.** The badge is driven only by `@status draft` in the file. Removing that line (after the lawyer's review) removes the badge — no code change. The first paragraph of each draft file also says that the text is a draft; it is removed together with `@status draft`.
8. **One version per document for all languages** (release-1 §6.16 rule 1): `@version` is equal in `terms_az/ru/en` and equal in `privacy_az/ru/en`.
9. **Bundled versions.** `lib/features/legal/legal_versions.dart` declares `const kTermsVersion = '2026-12-01'` and `const kPrivacyPolicyVersion = '2026-12-01'`. They must equal the `@version` of the assets (unit test, AC-T2). This is what the master reads, so this is what the app sends as accepted.
10. **Sign-in sends the bundled versions.** Every sign-in request (`POST /v1/auth/email/verify`, `/v1/auth/google`, `/v1/auth/apple`) sends `acceptedTermsVersion = kTermsVersion`, `acceptedPrivacyPolicyVersion = kPrivacyPolicyVersion` — never the values from `GET /v1/public/legal` or from `LEGAL_VERSION_MISMATCH.details`. Reason: the accepted version must be the version the master could read in this app.
11. **`GET /v1/public/legal` stays** as the Sign-in load gate exactly as in UI-21 (loading → buttons disabled; failure → `err_network` + retry). New: when it returns `termsVersion ≠ kTermsVersion` or `privacyPolicyVersion ≠ kPrivacyPolicyVersion`, the Sign-in screen shows the warning banner `err_legal_version` (new text, see Localization), **buttons stay enabled**: existing masters can still sign in (backend checks versions only when it creates an account, release-1 §6.16 rule 3).
12. **`400 LEGAL_VERSION_MISMATCH`** (new account, outdated app) → back to Sign-in with the same `err_legal_version` banner. The app does **not** retry with `details` versions. The email challenge stays valid on the server (AUTH-01 rule 3), so after updating the app the master can repeat within its TTL.
13. **Backend link (no backend code change).** `GET /v1/public/legal` returns `TERMS_VERSION` / `PRIVACY_POLICY_VERSION` from `AuthProperties.Legal` (`sheasy.legal.terms-version`, `sheasy.legal.privacy-policy-version`); verify compares accepted versions with them (`400 LEGAL_VERSION_MISMATCH`, `details.termsVersion`, `details.privacyPolicyVersion`). Release rule: the backend config of an environment equals the bundled versions of the app build that is distributed for it. Today dev (`application-dev.yml`) and test (`application-test.yml`) use `2026-12-01` = bundled; `stg`/`prod` env `TERMS_VERSION` and `PRIVACY_POLICY_VERSION` must be set to `2026-12-01` (Qabil, R1-06 runbook) — or to the new date if the lawyer-approved text gets one (rule 14).
14. **Changing a document** = in one PR: new text in all 3 files, new `@version` in all 3, new constant in `legal_versions.dart`; the backend env value changes when the app with that text is available to users. Before the public release (no store users yet) the switch is immediate. After release a switch blocks sign-up from older app versions until they update (rule 12) — the transition (backend accepting the previous version for a period, or a forced update) is part of the re-acceptance flow, out of scope (⚠️ D-1 below).
15. **Web.** The public web page of the policy is still needed for App Store / Google Play listings, the Google OAuth consent screen and the consent link of the online booking page — task REL-01 (D-104); the web page shows the same text and the same version (recommended: Fidan renders these same `.txt` files at build time, so there is one source).
16. **No price or plan names** in the texts (CLAUDE.md hard rule); no «Bir» prefix. Company data are placeholders in `[...]` until Tural provides them.
17. **Release blocker** (R1-07 checklist, Idrak): in a store build no asset contains `@status draft` or `[` placeholders; lawyer review done (Q-56).

### ⚠️ Discrepancies / Open Questions
| # | Discrepancy | Recommendation (used in this spec) |
|---|---|---|
| D-1 | release-1 §6.16 rule 3 and UI-21 rule 1: on `LEGAL_VERSION_MISMATCH` the app takes versions from `details` and repeats — that accepts a text the master never saw in the app. | ⚠️ Assumption (needs confirmation): send only bundled versions; on mismatch show «update the app» (rules 10–12). The transition period for the first post-release change goes with the re-acceptance flow. specs/release-1.md and UI-21 updated in this branch. |
| D-2 | UI-21, UI-30 and release-1 §6.16 rule 1: documents open on `https://{WEB_DOMAIN}/{locale}/legal/...`. D-104 replaces this for the app. | Updated in this branch; the web URL remains for stores and the booking page (REL-01). |
| D-3 | Roles under the Law of the Republic of Azerbaijan «Fərdi məlumatlar haqqında»: the booking consent text (release-1 §6.13 rule 3) says «the operator is Sheasy», while for clients entered by the master the master decides. | ⚠️ Assumption (needs confirmation, lawyer): Sheasy processes client data on the master's behalf; for the booking page Sheasy is the operator (Privacy §6). |
| D-4 | Cross-border transfer to the EU (D-37 hosting Frankfurt) — local-law requirements unknown. | ⚠️ Lawyer question, marked in the texts (Privacy §8). |
| D-5 | Company data (legal entity, VÖEN, address, support email, competent authority, city for disputes) — not in any document. | Placeholders in `[...]`; Tural provides. |

### Data
No API change. Mocks: none needed. Assets: `apps/mobile/assets/legal/*.txt` (6). Bundled constants: `legal_versions.dart`. Existing calls unchanged: `GET /v1/public/legal`, sign-in endpoints (only the source of `accepted*Version` changes).

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `legal_draft` (new) | Layihə | Черновик | Draft |
| `legal_version` (new, `{date}`) | Versiya: {date} | Версия: {date} | Version: {date} |
| `err_legal_version` (text changed) | Şərtlər yeniləndi. Yeni hesab yaratmaq üçün tətbiqi yeniləyin | Условия обновились. Чтобы создать аккаунт, обновите приложение | The terms have been updated. Update the app to create an account |
Existing keys reused: `legal_terms`, `legal_privacy`, `settings_legal`, `back`.

### ✅ Acceptance Criteria
**Screen**
- [ ] AC-S1: When «İstifadə şərtləri» is tapped on Sign-in (app language AZ), then `LegalDocumentScreen` opens with title «İstifadə şərtləri» and the content of `terms_az.txt`; no HTTP request is made (Dio mock records none) and `launchUrl` is not called.
- [ ] AC-S2: When «Məxfilik siyasəti» is tapped in Settings → Hüquqi with app language RU, then the screen shows the title «Политика конфиденциальности» and the content of `privacy_ru.txt`.
- [ ] AC-S3: When the app language is EN, then both documents open from the `_en` files; when the locale is any other code, then the `_az` file is used.
- [ ] AC-S4: When an asset has `@status draft`, then the badge «Layihə» / «Черновик» / «Draft» is shown at the top; for a test asset without it, then no badge.
- [ ] AC-S5: When the asset has `@version 2026-12-01`, then the line «Versiya: 01.12.2026» is shown (RU «Версия: 01.12.2026», EN «Version: 01.12.2026»).
- [ ] AC-S6: Given the parser input `@version 2026-12-01\n@status draft\n## A\ntext\n\n- item`, then it returns: version `2026-12-01`, draft `true`, blocks `[heading "A", paragraph "text", bullet "item"]`; `@` lines after the first content line are paragraphs.
- [ ] AC-S7: When back (app bar arrow, Android system back or iOS swipe) is used, then Sign-in (or Settings) is shown again with its previous state; on Sign-in `GET /v1/public/legal` is not called again.
- [ ] AC-S8: With text scale 2.0 on a 320 × 568 screen, light and dark, then no overflow error and the whole document scrolls to the last section.

**Versions and sign-in**
- [ ] AC-V1: When a new master signs in by email code, then `POST /v1/auth/email/verify` carries `acceptedTermsVersion = kTermsVersion` and `acceptedPrivacyPolicyVersion = kPrivacyPolicyVersion`; the same for `POST /v1/auth/google` and `POST /v1/auth/apple`.
- [ ] AC-V2: Given `GET /v1/public/legal` returns `{termsVersion: "2027-01-01", privacyPolicyVersion: "2026-12-01"}`, then the `err_legal_version` warning banner is shown, the sign-in buttons are enabled, and a following verify still sends `2026-12-01` for both fields.
- [ ] AC-V3: When verify returns `400 LEGAL_VERSION_MISMATCH` with `details.termsVersion = "2027-01-01"`, then Sign-in shows `err_legal_version`, and the next sign-in request sends the bundled versions, not `2027-01-01`.
- [ ] AC-V4: Given `GET /v1/public/legal` returns the bundled versions, then no banner is shown (regression of UI-21).
- [ ] AC-V5: Loading and failure of `GET /v1/public/legal` behave exactly as in UI-21 (buttons disabled; `err_network` + «Yenidən cəhd et»).

**Assets (unit tests, `test/features/legal/`)**
- [ ] AC-T1: All 6 files `assets/legal/{terms,privacy}_{az,ru,en}.txt` load through `rootBundle`, are non-empty and have at least one `## ` heading.
- [ ] AC-T2: `@version` of `terms_*` = `kTermsVersion` for all 3 languages; `@version` of `privacy_*` = `kPrivacyPolicyVersion` for all 3; both match `^\d{4}-\d{2}-\d{2}$`.
- [ ] AC-T3: All 3 language files of one document have the same number of `## ` headings (sections are translated, none dropped).
- [ ] AC-T4: No asset matches (Unicode regex) `\bBir\p{L}` (a «Bir…» name such as Birbank; the AZ word «Bir» followed by a space is allowed), `\bPro\b`, `\bFree\b` (case-sensitive: plan names), `(?i)premium`, or a price `\d+\s*AZN|₼`.

**Security / privacy**
- [ ] AC-P1: The screen writes nothing to logs or analytics and sends no request (verified with the Dio mock and log capture in AC-S1).

**Definition of Done**
- [ ] `flutter analyze` without errors; widget tests for AC-S1…S8, AC-V1…V5; unit tests AC-T1…T4.
- [ ] Golden test of `LegalDocumentScreen` with a short test asset (badge + heading + paragraph + bullet), light and dark.
- [ ] AZ/RU/EN `.arb` updated; `url_launcher` import removed where it becomes unused.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/public/legal | No (unchanged; only the mobile comparison is new) |
| POST | /v1/auth/email/verify, /v1/auth/google, /v1/auth/apple | No (unchanged; source of `accepted*Version` changes) |

### 📎 Dependencies
- D-104; UI-21 (Sign-in, `legalProvider`), UI-30 (Settings Legal group); AUTH-01 rule 3 / release-1 §6.16 (versions).
- Q-56: lawyer review of the texts; Tural: company data for the placeholders.
- Qabil: `TERMS_VERSION` / `PRIVACY_POLICY_VERSION` of `stg`/`prod` = bundled versions (R1-06).

### 🚫 Out of Scope
- Web pages `sheasy.az/{locale}/legal/terms|privacy` and the store privacy URL (REL-01, Fidan).
- Re-acceptance of changed documents by existing masters and the backend transition period (release-1 §3 out of scope; ⚠️ D-1).
- Consent text and policy version of the online booking page (BOOKING-02, TECH-20 F-6).
- Final legal wording (lawyer, Q-56); App Store App Privacy / Google Play Data Safety forms (R1-07).
- Removing `GET /v1/public/legal` from the mobile Sign-in (possible later; kept here to limit the change).
