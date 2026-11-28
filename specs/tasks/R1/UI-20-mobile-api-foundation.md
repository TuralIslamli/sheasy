## 🎫 TASK: [UI-20] Mobile: API client, secure session storage, error mapping

Owner: **Ivan** (senior) · Complexity: **L** · Security review: **Leyla** (token storage)

### Context
Mobile is on mocks (D-8). R1 needs a real backend; every feature screen depends on one consistent API layer.

### Figma reference
None (no UI). node ID = <TO_FILL_FROM_FIGMA_MCP> (n/a).

### Screen states
- Global: offline banner «İnternet bağlantısı yoxdur» when requests fail with no connectivity; session expired → Login with phone prefilled.

### Components
- `ApiClient` (Dio): base URL from `--dart-define=API_BASE_URL` (`https://{API_DOMAIN}/v1`), timeouts 10 s connect / 20 s receive, `Accept-Language` = app locale, JSON.
- `AuthInterceptor`: adds `Bearer`; on `401 UNAUTHORIZED` → single-flight `POST /v1/auth/refresh` → retry once; on `401 INVALID_REFRESH_TOKEN` → clear session → Login.
- `SessionStore`: `flutter_secure_storage` keys `sheasy_access_token`, `sheasy_refresh_token`, `sheasy_device_id`; nothing token-like in Hive/SharedPreferences.
- `ApiError` mapping: `ErrorResponse.code` → typed failure + localized message key (table in release-1 §9); unknown code → `error_generic`.
- Generated models (freezed + json_serializable) for all schemas in `specs/api.openapi.yaml` used by mobile; Money as `Decimal`/string, never `double`.
- Riverpod providers: `apiClientProvider`, `sessionProvider`, `meProvider` (replaces `userProvider` mock), `isProProvider` stays `false` and is not exposed in UI (D-25).

### Business rules
1. Only one refresh in flight; parallel 401s wait for it.
2. Timestamps parsed as UTC and displayed in `Asia/Baku` regardless of device tz (package `timezone`).
3. Logging interceptor only in debug, never logs bodies of `/auth/**`, headers `Authorization`, or tokens.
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
- [ ] `2026-12-02T06:00:00Z` is shown as `10:00` with device tz `Europe/London`.
- [ ] Every `ErrorResponse.code` in the OpenAPI list maps to a key (unit test over the list).
- [ ] `priceAmount "30.50"` round-trips without floating-point error.

### Definition of Done
`flutter analyze` clean; unit tests for interceptor, error mapping, time conversion; AZ/RU/EN keys; Leyla review.

### 🚫 Out of Scope
Feature screens; offline write queue; certificate pinning (Leyla to advise for later).
