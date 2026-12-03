## 🎫 TASK: [AUTH-02] Implement Google Sign-In and Sign in with Apple with account linking

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (required) · Created 2026-11-29 (D-56) · Updated 2026-11-29: security review F-03, F-08, F-11, F-13, verdict d (`docs/security/R1-auth-passwordless-review.md`)

### Context
Masters can enter with one tap: Google on iOS and Android, Apple on iOS (App Store guideline 4.8 requires Apple next to Google). A Google/Apple account with the same verified email as an existing Sheasy account must land in that account, not create a duplicate — but only when the provider's email is trustworthy as proof of ownership (Gmail, Google Workspace, iCloud, Apple relay); otherwise a former owner of a reused address could enter the account (F-03). Apple tokens must be revocable when the account is deleted (App Store 5.1.1(v)).

### Scope
- `POST /v1/auth/google`, `POST /v1/auth/apple`.
- `auth_identities` (data-models §2); local verification of provider ID tokens with cached JWKS.
- Apple `authorizationCode` → refresh token exchange and encrypted storage; `AppleIdentityTokenVerifier`, `AppleTokenClient.exchange(code)` and `AppleTokenRevoker` used by PROFILE-04 (Apple confirmation of deletion).
- Trusted-email rule for automatic linking; `409 EMAIL_SIGN_IN_REQUIRED`.
- Startup checks: `APPLE_TOKEN_ENC_KEY` length; `GOOGLE_AZP_CLIENT_IDS` required in `stg`/`prod` (added to `RequiredConfigGuard` by this task).
- Reuses `AccountCreationService` and `SessionService` from AUTH-01.

### Flow
1. Mobile gets `idToken` (Google SDK) or `identityToken` + `authorizationCode` (Apple, with `nonce = sha256(rawNonce)`).
2. `POST /v1/auth/google {idToken, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}` or `POST /v1/auth/apple {identityToken, authorizationCode, rawNonce, locale, accepted*}`.
3. Verify token → resolve user (identity → email → new) → (Apple) exchange code → session → `200 AuthSessionResponse {…, isNewUser}`.

### Business Rules
1. Google token checks (release-1 §6.3 rule 2): RS256 signature with a key from `https://www.googleapis.com/oauth2/v3/certs`; `iss ∈ {accounts.google.com, https://accounts.google.com}`; `aud ∈ GOOGLE_CLIENT_IDS` (comma-separated config); if the token has `azp`, then `azp ∈ GOOGLE_AZP_CLIENT_IDS` (comma-separated config: iOS client id + every Android client id) (F-13; ⚠️ Assumption Q-71: separate list, because the Android `azp` is the Android client id); `exp > now − 60 s`; `sub` non-empty. Any failure → `401 SOCIAL_TOKEN_INVALID`. Nonce: not sent in R1 (Leyla ✅, Q-68 c); if Ivan finds that the pinned `google_sign_in` version passes a nonce (UI-21), a follow-up adds `nonce` to `GoogleSignInRequest` and checks it here.
2. Apple token checks (§6.3 rule 3): RS256 signature with a key from `https://appleid.apple.com/auth/keys`; `iss = https://appleid.apple.com`; `aud = APPLE_BUNDLE_ID`; `exp > now − 60 s`; `nonce` = lower-case hex SHA-256 of `rawNonce`; `rawNonce` 32–128 chars (else `400 VALIDATION_ERROR`). Any failure → `401 SOCIAL_TOKEN_INVALID`.
3. JWKS cache per provider in Redis `jwks:{provider}`, TTL from `Cache-Control: max-age` (max 86400 s); token `kid` not in cache → one refetch; fetch failure with no cached keys → `503 PROVIDER_UNAVAILABLE`; fetch timeout 3 s.
4. Email from the token: `email` claim normalized as AUTH-01 rule 1 (an address that fails normalization counts as "no email"); `email_verified` must be `true` (Apple may send the string `"true"`); Apple `is_private_email` is informational only.
5. Resolution (one transaction):
   1. `auth_identities (provider, sub)` exists → that user; update `last_used_at`, `users.last_login_at`; `isNewUser = false`.
   2. else verified email present and `users.email` = email:
      - email **trusted** (rule 5a) → insert identity for that user (automatic linking); `isNewUser = false`. If the user already has an identity of this provider (`UNIQUE (user_id, provider)`) → sign in without linking, log `WARN identity_link_conflict` (ids only);
      - email not trusted → `409 EMAIL_SIGN_IN_REQUIRED` without `details`; nothing is created or linked; no Apple code exchange; log `INFO social_link_refused provider=… domain=…` (domain only, no local part).
   3. else verified email present (trusted or not) → legal check as AUTH-01 rule 11 (`400 LEGAL_VERSION_MISMATCH`) → `AccountCreationService.create(email, locale, versions, method)` + identity → `isNewUser = true`.
   4. else → `401 SOCIAL_EMAIL_UNVERIFIED`.
5a. **Trusted email** (F-03; release-1 §6.3 rule 5.2), checked on the normalized email: Google — ends with `@gmail.com` or `@googlemail.com`, or the token's `hd` claim is present and equals the email domain (case-insensitive); Apple — ends with `@privaterelay.appleid.com`, `@icloud.com`, `@me.com`, `@mac.com`, `@gmail.com` or `@googlemail.com`. The list is a code constant (not config) and covered by unit tests. The account key of an identity is always `(provider, sub)`, never the email.
6. Events: `account.created {method: google|apple}` on creation; `user.signed_in {method, isNewUser}` on every success.
7. Apple code exchange (§6.3 rule 4): `POST https://appleid.apple.com/auth/token` (`grant_type=authorization_code`, `code`, `client_id = APPLE_BUNDLE_ID`, `client_secret` = ES256 JWT with header `kid = APPLE_KEY_ID`, claims `iss = APPLE_TEAM_ID`, `iat = now`, `exp = now + 300`, `aud = https://appleid.apple.com`, `sub = APPLE_BUNDLE_ID`, signed with `APPLE_PRIVATE_KEY`). On success store `refresh_token` encrypted AES-256-GCM (`APPLE_TOKEN_ENC_KEY`, random 12-byte nonce, **AAD = `auth_identities.id`** as the 36-char lower-case UUID string in UTF-8, stored as **`v1:` + `base64(nonce ‖ ciphertext ‖ tag)`**, F-08) in `auth_identities.apple_refresh_token_enc`, replacing the previous value. Decryption: unknown prefix or failed authentication → treated as no token (`no_token`), logged `WARN apple_token_decrypt_failed` (identity id only). Timeout 5 s. Failure → sign-in still succeeds; `WARN apple_token_exchange_failed` (no token values), metric `apple_token_exchange_total{result}`, `result ∈ {stored, failed}` (Leyla ✅, Q-68 d). The exchange runs after the identity is resolved, outside the DB transaction.
7a. Startup: if `APPLE_TOKEN_ENC_KEY` is set it must be standard base64 decoding to exactly 32 bytes, else the app fails to start naming the key (required in `stg`/`prod`). `GOOGLE_AZP_CLIENT_IDS` is required in `stg`/`prod`.
7b. Alerts (routing by R1-06): `apple_token_exchange_total{result="failed"}` / all > 5 % over the last 60 min with ≥ 20 exchanges in the window; the same rule for `apple_revoke_total{result="failed"}`. This task exposes both metrics; R1-06 configures the alert rules.
8. `AppleTokenRevoker.revoke(userId)` (for PROFILE-04): for each Apple identity with a token → decrypt → `POST https://appleid.apple.com/auth/revoke` (`client_id`, `client_secret` as rule 7, `token`, `token_type_hint=refresh_token`), timeout 5 s, 1 retry after 1 s; returns `revoked | no_token | failed` and increments `apple_revoke_total{result}`; never throws. Overload `revokeToken(plainToken)` for the fresh token of PROFILE-04.
9. Rate limit Google + Apple together: **20** attempts per IP per rolling 15 min (`SOCIAL_IP_15MIN`, `social:ip:{ipHash}`) → `429 RATE_LIMITED`, `auth_rate_limited_total{reason="social_ip"}`.
10. Sessions exactly as AUTH-01 rules 14–16. Response `200 AuthSessionResponse`.
11. No name is accepted or stored from the providers (mobile pre-fills onboarding locally).
12a. No profile (dev, test, stg, prod) has a switch that skips signature, issuer, audience or nonce checks; tests sign tokens with a test key served by a mocked JWKS endpoint (F-11).
12. Logs: never `idToken`, `identityToken`, `authorizationCode`, Apple refresh token, `rawNonce`, raw email; `sub` values are logged only as the first 6 chars of their SHA-256.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `idToken` / `identityToken` is missing or longer than 4096 chars, then `400 VALIDATION_ERROR`.
- [ ] When `rawNonce` has 31 chars, then `400 VALIDATION_ERROR`.
- [ ] When `acceptedPrivacyPolicyVersion` is missing, then `400 VALIDATION_ERROR`.

**Core Logic** (tokens signed by a test key served from a mocked JWKS endpoint)
- [ ] When a valid Google token with a new verified email is sent with current versions, then `200`, `isNewUser = true`; `GET /v1/me` → `signInMethods = ["email","google"]`, `email` = the token email; one `auth_identities` row (`google`, `sub`).
- [ ] When the same Google `sub` signs in again, then `200`, `isNewUser = false`, no new user or identity.
- [ ] When a user created by email code (`aynur@gmail.com`) signs in with Google whose verified email is `Aynur@gmail.com`, then `200`, `isNewUser = false`, the Google identity is linked to that user, and the user's services and appointments are returned by the API (same `businessId`).
- [ ] When a user created by email code (`aynur@salon.az`) signs in with Google whose verified email is `aynur@salon.az` and `hd = salon.az`, then `200`, identity linked (Workspace).
- [ ] When a user created by email code (`aynur@salon.az`) signs in with Google whose verified email is `aynur@salon.az` and no `hd`, then `409 EMAIL_SIGN_IN_REQUIRED` without `details`, no `auth_identities` row is created, and the response body does not contain the email.
- [ ] When a user created by email code (`aynur@mail.ru`) signs in with Apple whose email is `aynur@mail.ru`, then `409 EMAIL_SIGN_IN_REQUIRED`, no identity row, and the mocked Apple token endpoint received no request.
- [ ] When a user created by email code (`aynur@icloud.com`) signs in with Apple with the same email, then `200`, identity linked.
- [ ] When a Google token with an untrusted email `new@mail.ru` (no user with it) is sent with current versions, then `200`, `isNewUser = true` (new accounts are allowed for any verified email).
- [ ] When `hd = other.az` and email `aynur@salon.az` (hd ≠ domain) and a user with that email exists, then `409 EMAIL_SIGN_IN_REQUIRED`.
- [ ] Unit test of the trusted-email rule covers each listed domain (trusted) and `gmail.com.evil.az`, `mail.ru`, `yandex.ru`, `outlook.com` (not trusted).
- [ ] When an Apple token with a relay email `x1y2@privaterelay.appleid.com` creates an account, then `GET /v1/me` → `emailIsPrivateRelay = true`, `signInMethods = ["email","apple"]`.
- [ ] When Apple sign-in succeeds and the mocked token endpoint returns a refresh token, then `apple_refresh_token_enc` starts with `v1:`, does not contain the plain token, and decrypts to it with `APPLE_TOKEN_ENC_KEY` and AAD = the row id.
- [ ] When the encrypted value of identity A is copied into the row of identity B, then `AppleTokenRevoker.revoke(userB)` returns `no_token` (AAD mismatch) and sends no request to Apple.
- [ ] When the mocked Apple token endpoint returns `400`, then sign-in still returns `200` and `apple_token_exchange_total{result="failed"}` increases.
- [ ] When `AppleTokenRevoker.revoke` runs for a user with a stored token, then the mocked revoke endpoint receives `token_type_hint=refresh_token` and the decrypted token; with the endpoint down it returns `failed` after 2 attempts without throwing.
- [ ] When an account is created via Google, then `domain_events` has `account.created {method: "google"}` and `user.signed_in {method: "google", isNewUser: true}`.
- [ ] When a new Google sign-in has an outdated `acceptedTermsVersion`, then `400 LEGAL_VERSION_MISMATCH` and no rows are created; for an existing identity the same request → `200`.

**Error Handling**
- [ ] When the Google token has a wrong `aud`, wrong `iss`, an `azp` not in `GOOGLE_AZP_CLIENT_IDS`, is expired by 61 s, or is signed by an unknown key, then `401 SOCIAL_TOKEN_INVALID`; with `azp` in the list or without `azp` (and the rest valid) → accepted.
- [ ] When the Apple token `nonce` ≠ sha256(`rawNonce`), then `401 SOCIAL_TOKEN_INVALID`.
- [ ] When the Google token has `email_verified = false` and no identity exists, then `401 SOCIAL_EMAIL_UNVERIFIED` and nothing is created.
- [ ] When the Apple token has no email and no identity exists, then `401 SOCIAL_EMAIL_UNVERIFIED`.
- [ ] When JWKS cannot be fetched and nothing is cached, then `503 PROVIDER_UNAVAILABLE`.
- [ ] When the 21st Google/Apple attempt comes from one IP within 15 min, then `429 RATE_LIMITED`.

**Security**
- [ ] HS256 tokens and tokens with `alg = none` are rejected (`401 SOCIAL_TOKEN_INVALID`).
- [ ] A token whose `kid` is absent from the cache triggers exactly one JWKS refetch per request.
- [ ] Logs contain no token, authorization code, nonce, Apple refresh token or raw email (log-capture test).
- [ ] `APPLE_PRIVATE_KEY`, `APPLE_TOKEN_ENC_KEY`, `GOOGLE_AZP_CLIENT_IDS` have no default in `stg`/`prod`; the app fails to start without them in those profiles.
- [ ] When `APPLE_TOKEN_ENC_KEY` decodes to 16 or 31 bytes, or is not base64, then the app fails to start naming the key (any profile).
- [ ] No configuration property disables token verification (code review + test: in the `dev` profile a token signed by an unknown key → `401 SOCIAL_TOKEN_INVALID`).
- [ ] Metrics `apple_token_exchange_total{result}` and `apple_revoke_total{result}` are exposed with only the label `result`.

**API Contract**
- [ ] Responses validate against `AuthSessionResponse` / `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/auth/google | No (provider token) |
| POST | /v1/auth/apple | No (provider token) |

### ↪️ Taken over from PROFILE-04 (D-85) — release gate for App Store 5.1.1(v)
Account deletion (`DELETE /v1/me`, PR #91) must be completed here; replace the `shortcut:` points in `AccountDeletionService`:
- [ ] Code variant: the stored Apple refresh token is revoked before the delete; Apple revoke unavailable → still `204`, `apple_revoke{result=failed}` logged (PROFILE-04 C3, C4).
- [ ] Apple variant: identity token verified (`sub` = linked identity, nonce, expiry, known key), `authorizationCode` exchanged, fresh token revoked → `204`; exchange failure → stored token revoked (PROFILE-04 C7, C8).
- [ ] `sub` of another identity, wrong nonce, expired token, unknown key → `400 REAUTH_FAILED`, nothing deleted; JWKS unavailable → `503`, nothing deleted (PROFILE-04 E4, E5, E8).
- [ ] The fresh Apple token is never written to the DB or Redis; logs of the full Apple path hold only ids (PROFILE-04 S2, S3).
- [ ] The 21st social attempt from one IP across sign-in and deletion → `429` (PROFILE-04 E9, shared `SOCIAL_IP_15MIN`).
- [ ] From AUTH-03 (C6, C7): after an email change, Google/Apple sign-in still reaches the same user; an Apple-relay user who changed to a trusted Gmail address links on Google sign-in.

### 📎 Dependencies
- AUTH-01 (`AccountCreationService`, `SessionService`), PROFILE-06 (`auth_identities`, config keys).
- For staging/prod and for UI-21 on real devices: Google Cloud OAuth clients and the Apple Developer Program account with a Sign in with Apple key (Tural — Q-66; Qabil configures). Tests use mocked JWKS / Apple endpoints and need no accounts.

### 🚫 Out of Scope
- Unlinking providers; linking a provider from Settings while signed in; merging two accounts.
- Apple server-to-server notifications, Google RISC (Leyla ✅ for R1, Q-68 f; `consent-revoked` / `account-delete` planned for R1.1).
- Sign in with Apple on Android / web; Facebook or other providers.
- Account deletion itself (PROFILE-04 calls `AppleIdentityTokenVerifier`, `AppleTokenClient`, `AppleTokenRevoker`).
- Confirmation-by-code linking (`409 LINK_CONFIRMATION_REQUIRED` + code to the email → link): the dearer alternative to F-03, not in R1.
- Alert rule configuration and routing (R1-06).
