## 🎫 TASK: [UI-20] Mobile: API client, secure session storage, error mapping

Owner: **Ivan** (senior) · Complexity: **L** · Security review: **Leyla** (token storage, local data encryption) · Updated 2026-11-29 (D-47, D-48)

### Context
Mobile is on mocks (D-8). R1 needs a real backend; every feature screen depends on one consistent API layer.

### Figma reference
None (no UI). node ID = <TO_FILL_FROM_FIGMA_MCP> (n/a).

### Screen states
- Global: offline banner «İnternet bağlantısı yoxdur» when requests fail with no connectivity; session expired → Sign-in screen (UI-21) with the last email pre-filled for the email flow (D-56).

### Components
- `ApiClient` (Dio): base URL from `--dart-define=API_BASE_URL` (production `https://api.sheasy.az/v1`, D-47), timeouts 10 s connect / 20 s receive, `Accept-Language` = app locale, JSON.
- `AuthInterceptor`: adds `Bearer`; on `401 UNAUTHORIZED` → single-flight `POST /v1/auth/refresh` → retry once; on `401 INVALID_REFRESH_TOKEN` → clear session → Login.
- `SessionStore`: `flutter_secure_storage` keys `sheasy_access_token`, `sheasy_refresh_token`, `sheasy_device_id`; nothing token-like in Hive/SharedPreferences.
- `SecureCache` (D-48): opens every Hive box that holds appointments, clients or day-off labels with `HiveAesCipher`; 256-bit key from `Hive.generateSecureKey()` stored in `flutter_secure_storage` key `sheasy_cache_key`; `wipe()` deletes those boxes from disk and the key. Called on logout (UI-30), on session expiry (`INVALID_REFRESH_TOKEN`) and after account deletion.
- Platform config: Android `android:allowBackup="false"`, `android:fullBackupContent="false"` and `android:dataExtractionRules` excluding all domains from cloud backup and device transfer; iOS default data protection (`NSFileProtectionCompleteUntilFirstUserAuthentication`, ⚠️ Q-60 e).
- `ApiError` mapping: `ErrorResponse.code` → typed failure + localized message key (table in release-1 §9); unknown code → `error_generic`.
- Generated models (freezed + json_serializable) for all schemas in `specs/api.openapi.yaml` used by mobile; Money as `Decimal`/string, never `double`.
- Riverpod providers: `apiClientProvider`, `sessionProvider`, `meProvider` (replaces `userProvider` mock), `isProProvider` stays `false` and is not exposed in UI (D-25).

### Business rules
1. Only one refresh in flight; parallel 401s wait for it.
2. Timestamps parsed as UTC and displayed in `Asia/Baku` regardless of device tz (package `timezone`).
3. Logging interceptor only in debug (`kDebugMode`), never logs bodies of `/auth/**` and `/public/**`, headers `Authorization`, or tokens. Release builds: no Dio logging interceptor registered and `debugPrint` replaced by a no-op.
4. Mock mode kept behind `--dart-define=USE_MOCKS=true` for UI work.

### Data
All R1 endpoints; this task implements the client layer and `GET /v1/me`.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `error_generic` | Xəta baş verdi. Yenidən cəhd edin | Произошла ошибка. Попробуйте снова | Something went wrong. Try again |
| `offline` | İnternet bağlantısı yoxdur | Нет подключения к интернету | No internet connection |
| `session_expired` | Sessiyanın vaxtı bitib. Yenidən daxil olun | Сессия истекла. Войдите снова | Session expired. Log in again |

### ✅ Acceptance Criteria
- [ ] When the access token is expired, then exactly one refresh is called for 3 parallel requests and all 3 succeed.
- [ ] When refresh returns `401 INVALID_REFRESH_TOKEN`, then tokens are deleted and Login opens with `session_expired`.
- [ ] Tokens exist only in secure storage (test inspects Hive boxes and SharedPreferences).
- [ ] The `appointments_cache` box file on disk does not contain a known client name in plain text (test writes «Aysel» and greps the file bytes).
- [ ] When refresh returns `401 INVALID_REFRESH_TOKEN`, then `SecureCache.wipe()` runs (boxes and `sheasy_cache_key` removed).
- [ ] Release build: `AndroidManifest.xml` has `allowBackup=false` and data-extraction rules; no logging interceptor is registered (unit test on the Dio instance built with `kReleaseMode`).
- [ ] `RATE_LIMITED` maps to `err_rate_limited`; `BOOKING_LIMIT_REACHED`, `CAPTCHA_INVALID` are web-only and map to `error_generic` in mobile.
- [ ] `2026-12-02T06:00:00Z` is shown as `10:00` with device tz `Europe/London`.
- [ ] Every `ErrorResponse.code` in the OpenAPI list maps to a key (unit test over the list).
- [ ] `priceAmount "30.50"` round-trips without floating-point error.

### Definition of Done
`flutter analyze` clean; unit tests for interceptor, error mapping, time conversion; AZ/RU/EN keys; Leyla review.

### 🚫 Out of Scope
Feature screens; offline write queue; certificate pinning (Leyla to advise for later); Sentry in mobile.
