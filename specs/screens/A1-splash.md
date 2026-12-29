# A1 Splash

Status: implemented (UI-20, UI-21, UI-22, TECH-60). Updated 23.12.2026 by Sergei (DOC-04): start without waiting for the server (TECH-60) and the late onboarding (D-181), described from the code of candidate 4 (`e0f8e5b`): `apps/mobile/lib/app.dart`, `core/navigation/main_shell.dart`, `core/providers/api_providers.dart`, `features/splash/splash_screen.dart`.

## Purpose

Initial loading screen while the app checks locale, theme and session state, and chooses the start screen.

## States

- Loading
- Authenticated redirect
- Unauthenticated redirect
- Error fallback

## Start rules

1. The splash animation runs 2.7 s. The splash stays until the start screen is known, so the app never shows a blank screen.
2. No stored refresh token, or the token storage cannot be read → Sign-in (UI-21). A cold start without tokens shows no `session_expired`.
3. With a stored session the app asks `GET /v1/me` and waits at most **4 s** (`meLimit`), counted from the launch:
   - the answer says onboarding is not finished (`profile.onboardingCompletedAt = null`) → onboarding from the Sector step (UI-22 rule 4);
   - otherwise → Home (`MainShell`);
   - no answer in 4 s (no network, server down, timeout) or an error → Home. The session is kept; nothing is deleted.
4. Sign-in waits for `/v1/me` the same 4 s at most, then goes on the same way.
5. Home opened without `/v1/me` asks for it again: every **10 s** while the app is in the foreground, and once when the connection is back. When the answer comes:
   - the account language is applied;
   - if onboarding is not finished, onboarding opens only when nothing is open above Home (no form, sheet or pushed screen). An open form is never closed for it (D-181). It opens once, when the last screen above Home closes.
6. While the app is offline, Home checks for the server every 10 s with `GET /v1/me`; a failed check does not put the screens into an error state. The offline banner follows UI-20.

## Observed and assumed

- Read in the code of candidate 4 (not run): rules 1–6. Tests: `apps/mobile/test/app_session_test.dart`.
- ⚠️ Assumption (Sergei, from the code; not checked on a device; Ivan's own list of TECH-60 assumptions was not available for this update): a master with an unfinished onboarding who starts the app without a network sees Home first and is moved to onboarding when the server answers. Accepted for R1 by D-181 with the rule «nothing open above Home».
- ⚠️ Assumption: 4 s is enough for `/v1/me` on a normal mobile network; on a slow network the app starts on Home and moves to onboarding later (rule 5). There is no separate text for this case.
