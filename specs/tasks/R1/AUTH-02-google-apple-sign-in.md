## 🎫 TASK: [AUTH-02] Implement Google Sign-In and Sign in with Apple with account linking

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (required) · Created 2026-11-29 (D-56)

### Context
Masters can enter with one tap: Google on iOS and Android, Apple on iOS (App Store guideline 4.8 requires Apple next to Google). A Google/Apple account with the same verified email as an existing Sheasy account must land in that account, not create a duplicate. Apple tokens must be revocable when the account is deleted (App Store 5.1.1(v)).

### Scope
- `POST /v1/auth/google`, `POST /v1/auth/apple`.
- `auth_identities` (data-models §2); local verification of provider ID tokens with cached JWKS.
- Apple `authorizationCode` → refresh token exchange and encrypted storage; `AppleTokenRevoker` used by PROFILE-04.
- Reuses `AccountCreationService` and `SessionService` from AUTH-01.

### Flow
1. Mobile gets `idToken` (Google SDK) or `identityToken` + `authorizationCode` (Apple, with `nonce = sha256(rawNonce)`).
2. `POST /v1/auth/google {idToken, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}` or `POST /v1/auth/apple {identityToken, authorizationCode, rawNonce, locale, accepted*}`.
3. Verify token → resolve user (identity → email → new) → (Apple) exchange code → session → `200 AuthSessionResponse {…, isNewUser}`.

### Business Rules
1. Google token checks (release-1 §6.3 rule 2): RS256 signature with a key from `https://www.googleapis.com/oauth2/v3/certs`; `iss ∈ {accounts.google.com, https://accounts.google.com}`; `aud ∈ GOOGLE_CLIENT_IDS` (comma-separated config); `exp > now − 60 s`; `sub` non-empty. Any failure → `401 SOCIAL_TOKEN_INVALID`.
2. Apple token checks (§6.3 rule 3): RS256 signature with a key from `https://appleid.apple.com/auth/keys`; `iss = https://appleid.apple.com`; `aud = APPLE_BUNDLE_ID`; `exp > now − 60 s`; `nonce` = lower-case hex SHA-256 of `rawNonce`; `rawNonce` 32–128 chars (else `400 VALIDATION_ERROR`). Any failure → `401 SOCIAL_TOKEN_INVALID`.
3. JWKS cache per provider in Redis `jwks:{provider}`, TTL from `Cache-Control: max-age` (max 86400 s); token `kid` not in cache → one refetch; fetch failure with no cached keys → `503 PROVIDER_UNAVAILABLE`; fetch timeout 3 s.
4. Email from the token: `email` claim normalized as AUTH-01 rule 1 (an address that fails normalization counts as "no email"); `email_verified` must be `true` (Apple may send the string `"true"`); Apple `is_private_email` is informational only.
5. Resolution (one transaction):
   1. `auth_identities (provider, sub)` exists → that user; update `last_used_at`, `users.last_login_at`; `isNewUser = false`.
   2. else verified email present and `users.email` = email → insert identity for that user (automatic linking, ⚠️ Q-68 e); `isNewUser = false`. If the user already has an identity of this provider (`UNIQUE (user_id, provider)`) → sign in without linking, log `WARN identity_link_conflict` (ids only).
   3. else verified email present → legal check as AUTH-01 rule 11 (`400 LEGAL_VERSION_MISMATCH`) → `AccountCreationService.create(email, locale, versions, method)` + identity → `isNewUser = true`.
   4. else → `401 SOCIAL_EMAIL_UNVERIFIED`.
6. Events: `account.created {method: google|apple}` on creation; `user.signed_in {method, isNewUser}` on every success.
7. Apple code exchange (§6.3 rule 4): `POST https://appleid.apple.com/auth/token` (`grant_type=authorization_code`, `code`, `client_id = APPLE_BUNDLE_ID`, `client_secret` = ES256 JWT with header `kid = APPLE_KEY_ID`, claims `iss = APPLE_TEAM_ID`, `iat = now`, `exp = now + 300`, `aud = https://appleid.apple.com`, `sub = APPLE_BUNDLE_ID`, signed with `APPLE_PRIVATE_KEY`). On success store `refresh_token` encrypted AES-256-GCM (`APPLE_TOKEN_ENC_KEY`, random 12-byte nonce, stored `base64(nonce ‖ ciphertext ‖ tag)`) in `auth_identities.apple_refresh_token_enc`, replacing the previous value. Timeout 5 s. Failure → sign-in still succeeds; `WARN apple_token_exchange_failed` (no token values), metric `apple_token_exchange_total{result}` (⚠️ Q-68 d). The exchange runs after the identity is resolved, outside the DB transaction.
8. `AppleTokenRevoker.revoke(userId)` (for PROFILE-04): for each Apple identity with a token → decrypt → `POST https://appleid.apple.com/auth/revoke` (`client_id`, `client_secret` as rule 7, `token`, `token_type_hint=refresh_token`), timeout 5 s, 1 retry after 1 s; returns `revoked | no_token | failed`; never throws.
9. Rate limit Google + Apple together: **20** attempts per IP per rolling 15 min (`social:ip:{ipHash}`) → `429 RATE_LIMITED`.
10. Sessions exactly as AUTH-01 rules 14–16. Response `200 AuthSessionResponse`.
11. No name is accepted or stored from the providers (mobile pre-fills onboarding locally).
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
- [ ] When an Apple token with a relay email `x1y2@privaterelay.appleid.com` creates an account, then `GET /v1/me` → `emailIsPrivateRelay = true`, `signInMethods = ["email","apple"]`.
- [ ] When Apple sign-in succeeds and the mocked token endpoint returns a refresh token, then `apple_refresh_token_enc` is non-null, does not contain the plain token, and decrypts to it with `APPLE_TOKEN_ENC_KEY`.
- [ ] When the mocked Apple token endpoint returns `400`, then sign-in still returns `200` and `apple_token_exchange_total{result="failed"}` increases.
- [ ] When `AppleTokenRevoker.revoke` runs for a user with a stored token, then the mocked revoke endpoint receives `token_type_hint=refresh_token` and the decrypted token; with the endpoint down it returns `failed` after 2 attempts without throwing.
- [ ] When an account is created via Google, then `domain_events` has `account.created {method: "google"}` and `user.signed_in {method: "google", isNewUser: true}`.
- [ ] When a new Google sign-in has an outdated `acceptedTermsVersion`, then `400 LEGAL_VERSION_MISMATCH` and no rows are created; for an existing identity the same request → `200`.

**Error Handling**
- [ ] When the Google token has a wrong `aud`, wrong `iss`, is expired by 61 s, or is signed by an unknown key, then `401 SOCIAL_TOKEN_INVALID`.
- [ ] When the Apple token `nonce` ≠ sha256(`rawNonce`), then `401 SOCIAL_TOKEN_INVALID`.
- [ ] When the Google token has `email_verified = false` and no identity exists, then `401 SOCIAL_EMAIL_UNVERIFIED` and nothing is created.
- [ ] When the Apple token has no email and no identity exists, then `401 SOCIAL_EMAIL_UNVERIFIED`.
- [ ] When JWKS cannot be fetched and nothing is cached, then `503 PROVIDER_UNAVAILABLE`.
- [ ] When the 21st Google/Apple attempt comes from one IP within 15 min, then `429 RATE_LIMITED`.

**Security**
- [ ] HS256 tokens and tokens with `alg = none` are rejected (`401 SOCIAL_TOKEN_INVALID`).
- [ ] A token whose `kid` is absent from the cache triggers exactly one JWKS refetch per request.
- [ ] Logs contain no token, authorization code, nonce, Apple refresh token or raw email (log-capture test).
- [ ] `APPLE_PRIVATE_KEY`, `APPLE_TOKEN_ENC_KEY` have no default in `stg`/`prod`; the app fails to start without them in those profiles.

**API Contract**
- [ ] Responses validate against `AuthSessionResponse` / `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/auth/google | No (provider token) |
| POST | /v1/auth/apple | No (provider token) |

### 📎 Dependencies
- AUTH-01 (`AccountCreationService`, `SessionService`), PROFILE-06 (`auth_identities`, config keys).
- For staging/prod and for UI-21 on real devices: Google Cloud OAuth clients and the Apple Developer Program account with a Sign in with Apple key (Tural — Q-66; Qabil configures). Tests use mocked JWKS / Apple endpoints and need no accounts.

### 🚫 Out of Scope
- Unlinking providers; linking a provider from Settings while signed in; merging two accounts.
- Apple server-to-server notifications, Google RISC (⚠️ Q-68 f).
- Sign in with Apple on Android / web; Facebook or other providers.
- Account deletion itself (PROFILE-04 calls `AppleTokenRevoker`).
