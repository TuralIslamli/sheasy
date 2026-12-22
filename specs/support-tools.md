# Support tools: SUP-T1, SUP-T2, SUP-T3, SUP-T4, SUP-T6, SUP-T9

**Version:** 1.2 · 22.12.2026 · Sergei (analyst). 1.2: Render Shell/SSH checked by Qabil (S2 closed), Hobby vs Pro for S1. 1.1: Leyla review (port guard filter, Host check, duplicate keys, input regex, double entry of the new email, global limits, no LIKE, SSRF, AUTH-02 unlink).
**Status:** draft, needs review by Rufat (backend senior), Leyla (security) and Qabil (devops, §2 hosting checks).
**Goal:** remove hand-written SQL in production from support before the first masters. Support is run by Tural with one engineer (`docs/ops/support-runbook.md` §2, assumption A1).
**Sources:** `docs/ops/support-runbook.md` v1.1 (branch `feat/SUP-T7-T8-email-change-guard`, PR #169) §2, §3, §5, §6.1–§6.6, §8; `specs/release-1.md` §6.4, §6.6, §6.7, §6.15, §6.20, §8, §8.1, §8.2; `docs/SECURITY.md`; `docs/infra/deploy-plan.md`; code on `main` (22.12.2026) and on PR #169: `SessionService`, `LogoutAllService`, `EmailChangeService`, `AccountDeletionService`, `PublicGetLimit`, `PiiMasker`, `PiiHasher`, `docker/backend/Dockerfile`, `V5__email_change_log.sql`.

Markers: **Verified** = checked against code or an approved spec on 22.12.2026. **⚠️ Assumption (needs confirmation)** = my recommendation, listed again in §10.

Free / Pro: these are internal tools. They behave the same for Free and Pro accounts; no entitlement is checked or changed.

---

## 1. Context

Today every support action of the runbook (§6.1–§6.6) is raw `psql` / `redis-cli` in production: a typo in `WHERE` changes another master's account, HMAC for `email_change_log` is computed by hand, and nothing is audited automatically. This spec defines five commands and an audit table:

| ID | Command | Replaces runbook | Scenarios |
|---|---|---|---|
| SUP-T1 | `find` — find an account (read only) | §6.1 | A2, B3, B4, C2, D4, E3, F3 |
| SUP-T2 | `revoke-sessions` — end all sessions, delete devices | §6.2 | B5, C5, D6 |
| SUP-T3 | `change-email` — set a new account email | §6.3 (+ §6.2) | B5, C5, D6 |
| SUP-T6 | `clear-phone` — remove the contact phone | §6.6 | F4 |
| SUP-T4 | `delete-account` — delete without a code | §6.4 | A6, E7 |
| SUP-T9 | `support_actions` — audit row for every command | §3 (partly) | all |

SUP-T5 (business block flag) and SUP-T7/T8 (email change log, deletion lock — PR #169) are not in this spec.

---

## 2. How commands are invoked

### 2.1 What exists today (Verified)

- **`SHEASY_INTERNAL_API_KEY`** is the web server's name (Vercel, `apps/web/src/lib/api-server.ts`) for the backend secret `WEB_INTERNAL_KEY` (`sheasy.web-internal-key`). The web sends it as `X-Internal-Key` on the SSR request `GET /v1/public/masters/{slug}`. Its **only** effect (`PublicGetLimit`): a correct key (constant-time compare) moves that request from the per-IP bucket (`rl:public:get:{ipHash}`) to one shared bucket of 600 requests/min; a wrong key falls back to the per-IP bucket and counts `internal.key.invalid`. It grants no data and no write. The value lives in two places: Render (backend) and Vercel (web).
- There are no admin endpoints, no roles and no admin UI. All `/v1/*` routes act for the master's own JWT or are public.
- Backend runs on Render as one Docker web service (Frankfurt). Image `eclipse-temurin:21-jre` (Ubuntu, has `bash` and `curl`), JVM sized `-XX:MaxRAMPercentage=75`, port `8080` routed by Render. Secrets are in a Render Environment Group. The Render account is created through GitHub with 2FA (`docs/infra/deploy-plan.md`, step «Render»).

### 2.2 Options

| | A. Internal HTTP endpoints on the public API | B. CLI: second JVM in the backend container | C. Spring Shell | D. Separate admin service | **E. Loopback-only support port + `sheasy-support` script (recommended)** |
|---|---|---|---|---|---|
| How | `/internal/support/*` on `api.sheasy.az` behind a new admin credential | `java -jar app.jar support …` started from Render Shell/SSH; non-web Spring context | Interactive shell (`spring-shell`) in a second JVM | Second Render service from the same image, `admin` profile, private network | Second Tomcat connector on `127.0.0.1:8081` inside the running backend; script in the image calls it with `curl`; engineer enters via Render Shell or SSH |
| Who authenticates | New credential per person (key + TOTP), must be built | Render account (2FA) | Render account (2FA) | Render account (2FA) to reach it + something inside | Render account (2FA); nothing new to build |
| Network exposure | Internet-facing; needs IP allowlist (Tural's IP is dynamic; Cloudflare WAF rule or VPN) | none | none | Render private network only | none: port bound to loopback, not routed by Render |
| Second factor | must be built (TOTP) | Render / GitHub 2FA | Render / GitHub 2FA | Render / GitHub 2FA | Render / GitHub 2FA |
| Production risk | low | **high:** second JVM with `MaxRAMPercentage=75` in the same container (Starter = 512 MB) → OOM kill of production; even with `-Xmx` small, ~250 MB extra | same as B + new dependency (native-free, but Leyla review) | low | low: no extra process; one request at a time |
| New secrets | yes (admin keys, TOTP seeds) | no | no | no | no |
| Code | most (auth, TOTP, allowlist, rate limit, audit) | medium (non-web bootstrap, disable Flyway and `@Scheduled`, output) | medium + dependency | medium + infra | small (connector + filter + 5 controllers + bash script) |
| Money | 0 (Cloudflare free) or VPN | needs bigger instance or Render one-off jobs (per second) | same as B | +1 Render instance per month | 0 beyond the paid prod instance that is needed anyway |
| PII in argv / history | no (body) | yes unless prompted | no | — | no: the script reads PII with `read -rs` and sends it on stdin to `curl --data @-` |

**Never** reuse `WEB_INTERNAL_KEY` / `SHEASY_INTERNAL_API_KEY` for support: it sits in Vercel, so a Vercel compromise would become admin access. Support endpoints ignore `X-Internal-Key` (AC S-SEC-3).

### 2.3 Recommendation: option E

Reasons: no internet exposure, no new credential or secret, second factor inherited from Render, no second JVM, zero extra cost, smallest code. Whoever can open Render Shell can already read `DB_URL` from the environment, so the support port grants no privilege that the person does not already have; it only makes the action safe (validated, transactional, audited) instead of raw SQL.

Accepted limits:
1. The actor is **declared** (`--actor`), checked against an allowlist; Render Shell does not tell the backend who opened it. Commands typed inside Shell are **not** logged by Render, so `support_actions` (+ the `support_action` log line) is the only record of **what** was done. ⚠️ S1 (open, Tural's money decision):
   - **Hobby workspace (1 member):** only Tural has a Render login; `SUPPORT_ACTORS = tural`, `--actor` is always `tural`; the engineer helps without his own access (Tural runs the command). No extra cost.
   - **Pro workspace ($25/month flat, Qabil checked 22.12.2026 on render.com; plans since 23.04.2026: Hobby / Pro / Scale / Enterprise):** unlimited members, **mandatory 2FA** for the workspace, audit log of logins and `StartShellEvent` / `EndShellEvent` (kept ≥ 90 days) — shows **who** opened Shell and when. Then `SUPPORT_ACTORS = tural,<engineer>` with personal logins (S8).
2. **Render Shell / SSH — Verified by Qabil (22.12.2026, S2 closed):** available only on a **paid** web service instance (Starter and up); the prod backend is paid anyway (D-37). The **Free** instance (dev) has no Shell: on dev the script is tested locally in Docker (`docker exec` into the backend container). For **SSH** the image must have a home directory with `~/.ssh` for the runtime user and nothing else listening on port 22 (SUP-T0 Dockerfile change: today the user `app` is created with `--no-create-home`). The fallback (option A with Cloudflare Access) is no longer needed.

### 2.4 Runtime contract (all commands)

1. **Port.** The backend opens a second Tomcat `Connector` on `${SUPPORT_PORT}` (default `8081`) with an **explicit** `address = 127.0.0.1` set on the connector itself (not inherited from `server.address`). Render routes only `PORT` (8080); `8081` is never published in Docker (`EXPOSE`), docker-compose or Render. If a separate management port is ever introduced (`management.server.port`), it also gets an explicit `management.server.address`; no port of the backend binds to `0.0.0.0` except `PORT`. `SUPPORT_ENABLED` (default `true` in `prod`/`stg`/`dev`, `false` in `test` unless the test enables it).
2. **Port guard filter.** A separate servlet filter `SupportPortGuardFilter` with order `Ordered.HIGHEST_PRECEDENCE` — before `RequestLoggingFilter`, before the Spring Security filter chain and before any controller — decides on every request:
   - path `/internal/support/**` is let through **only** if all hold: (a) `request.getLocalPort() == SUPPORT_PORT`; (b) `request.getRemoteAddr()` is loopback (`127.0.0.1` or `::1`); (c) the `Host` header is exactly one of `127.0.0.1:${SUPPORT_PORT}`, `localhost:${SUPPORT_PORT}`, `[::1]:${SUPPORT_PORT}` (protects against DNS rebinding from a browser on a developer machine);
   - any request on the support port to a path other than `/internal/support/**` (`/v1/**`, `/actuator/**`, `/`) is refused;
   - refused → `404 NOT_FOUND` with the same body as an unknown route, written by the filter itself; the request never reaches the security chain or a controller; log `WARN support_rejected reason=wrong_port|not_loopback|bad_host|wrong_path` (no body, no headers, no IP).
   - `X-Forwarded-For` and `CF-Connecting-IP` are ignored on the support port.
3. **Own security chain, no JWT.** A separate `SecurityFilterChain` with `securityMatcher` = requests whose local port is `SUPPORT_PORT` (ordered before the API chain): no JWT filter, no CORS, no session, CSRF off (no browser client, Host check above), all other requests of this port denied. The API chain on 8080 never matches `/internal/support/**` (the guard filter has already answered `404`). The master's JWT, `X-Internal-Key` and any `Authorization` header are ignored on the support port.
4. **Headers (required on every request):**
   - `X-Support-Actor`: lower-case name from `SUPPORT_ACTORS` (comma list, env, required in `prod`/`stg`; startup fails if empty there). Pattern `^[a-z][a-z0-9_-]{1,31}$`. ⚠️ S1: `tural` on Hobby; `tural,<engineer>` only with personal logins on Pro (§2.3).
   - `X-Support-Ticket`: number of the support journal row (runbook §3), pattern `^[0-9]{4}-[0-9]{3,5}$` (e.g. `2027-007`).
   - Missing or invalid → `400 VALIDATION_ERROR`, `details.fields[] = {field: actor|ticket, code: required|invalid|not_allowed}`; nothing is executed; no audit row (§5.3 rule 4).
5. **Body.** JSON only, `Content-Type: application/json`, ≤ 256 KB (same limit as the API). PII (email, phone) is accepted **only in the body**, never in the path or query. Duplicate keys are rejected: Jackson `JsonParser.Feature.STRICT_DUPLICATE_DETECTION` is enabled **globally** (whole API, not only the support port; for the API it only turns an ambiguous body into `400`) → `{"confirm": false, "confirm": true}` → `400 VALIDATION_ERROR`.
6. **Preview and confirm.** Every changing command (T2, T3, T4, T6) runs as **preview** unless the body has `"confirm": true`: preview returns what would change and writes nothing except the audit row with `outcome = preview`. With `confirm: true` it executes.
7. **Rate limits.** They protect **only against mistakes** (a script loop, a wrong paste); they are not a security control: anyone with shell access can also reach the database directly. All fail closed (Redis down → `500 INTERNAL_ERROR`); exceeding any → `429 RATE_LIMITED` with `Retry-After` (seconds):
   - `sup:rl:{actor}`: 60 requests per rolling 60 min per actor (all commands, previews included);
   - `sup:rl:all`: 100 requests per rolling 60 min for all actors together;
   - `sup:rl:delete`: 5 executed `delete-account` (`confirm: true`) per rolling 24 h for all actors together (previews do not count).
8. **One account per call.** Commands T2, T3, T4, T6 take exactly one `userId` (UUIDv4) in the path; no bulk operations.
9. **Errors.** `ErrorResponse {code, message, details?, traceId}`, no stack traces (release-1 §8 rule 4). Codes used by support commands:

| HTTP | `code` | When |
|---|---|---|
| 400 | `VALIDATION_ERROR` | missing / invalid actor, ticket, `userId`, email, phone, mode, window; `details.fields[]` |
| 404 | `NOT_FOUND` | no user with `userId`; path not served on this port |
| 409 | `EMAIL_TAKEN` | T3: new email belongs to another user (also on a DB unique violation) |
| 409 | `PHONE_MISMATCH` (**new**) | T6: the phone in the body is not the account's current `contact_phone` |
| 409 | `NO_CONTACT_PHONE` (**new**) | T6: the account has no business or `contact_phone` is already `NULL` |
| 409 | `DELETE_LOCKED_RECENT_EMAIL_CHANGE` | T4: last email change younger than 7 days; `details.lockedUntil` (UTC, ISO-8601) — from PR #169 |
| 429 | `RATE_LIMITED` | rule 7 |
| 500 | `INTERNAL_ERROR` | unexpected; transaction rolled back |

10. **Output masking.** Responses never contain a full email or phone: emails as `PiiMasker.maskEmail` (`a***@gmail.com`), phones as `PiiMasker.maskPhone` (`+99450***4567`). **One exception:** the preview of `change-email` returns `newEmail` in full (§3.3), so the operator can catch a typo before `--confirm`; it goes only to the loopback terminal and is never logged or stored. Never returned: codes, tokens, HMAC values, `display_name`, client data, appointment data, IPs.
11. **Logging (mandatory).** Every request that passed actor and ticket validation logs exactly one `INFO support_action action={} actor={} ticket={} userId={} outcome={}` (no PII), also when `support_actions` gets a row. Every refused request logs `WARN support_rejected reason={}` with `reason` ∈ `wrong_port|not_loopback|bad_host|wrong_path|actor|ticket|body|rate_limited` — never the body, headers or input values. Field names `email`, `newEmail`, `phone`, `contactPhone` are already masked by the log configuration (`logback-spring.xml`, `MaskingMessageJsonProvider`); the access log of the support port follows the same rules as the API (`RequestLoggingFilter`). Request bodies are never logged.
12. **Time.** All timestamps in responses are UTC ISO-8601 with `Z`. The script prints them as returned; the runbook converts to Asia/Baku.

### 2.5 `sheasy-support` script

File `docker/backend/sheasy-support` (bash), copied into the image as `/app/sheasy-support`, mode `0555`, owner root. Uses only `bash` and `curl` (already in the image).

```
sheasy-support <command> --actor <name> --ticket <YYYY-NNN> [--user <uuid>] [--confirm]
commands: find-email | find-slug <slug> | find-phone | find-masked | revoke-sessions | change-email | clear-phone | delete-account
```

1. Emails and phones are **never** arguments: the script asks for them with `read -rs` (no echo, not in shell history), builds the JSON and sends it with `curl -sS --data @- http://127.0.0.1:${SUPPORT_PORT:-8081}/internal/support/v1/…` (body on stdin, so not in `ps`). Values are `unset` after the call.
   - **Before** building the JSON every entered value is checked with a strict regex; no `"`, `\`, spaces inside or control characters can pass, so string concatenation cannot break the JSON. Email: `^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$` (≤ 254 chars, surrounding spaces trimmed first); phone: `^\+994[0-9]{9}$`; `userId`: `^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$`; actor and ticket: patterns of §2.4 rule 4. No match → exit `2`, nothing sent.
   - `change-email` asks for the new email **twice** and compares both entries (after trim, case-insensitive); different → `Emails do not match`, exit `2`, nothing sent.
2. Slug (public) and `userId` (not PII) may be arguments.
3. Output: the JSON response as is, then one line `OK` or `ERROR <code>`.
4. Exit codes: `0` success (HTTP 2xx), `1` error response (HTTP ≥ 400), `2` usage error (unknown command, missing argument; nothing sent), `3` backend not reachable.
5. Without `--confirm` changing commands run as preview (§2.4 rule 6); the script prints `PREVIEW — nothing changed. Repeat with --confirm.`

---

## 3. Commands

Base path on the support port: `/internal/support/v1`.

### 3.1 SUP-T1 `find` — find an account (read only)

`POST /internal/support/v1/accounts/search`

Request — exactly one mode:

| `mode` | Fields | Rule |
|---|---|---|
| `email` | `email` | normalized: trim, lower-case; must match the `users_email_ck` format, ≤ 254 chars |
| `slug` | `slug` | trim, lower-case; `^[a-z0-9-]{3,30}$`; current **or** historical slug (`business_slugs`) |
| `phone` | `phone` | E.164 `^\+994[0-9]{9}$` exactly (no spaces); compared with `businesses.contact_phone` |
| `masked` | `firstChar`, `domain`, `changedFrom`, `changedTo` | `firstChar` = 1 char `[a-z0-9]`; `domain` lower-cased, `^[a-z0-9-]+(\.[a-z0-9-]+)+$`; window `changedFrom < changedTo`, length ≤ 48 h, `changedTo` ≤ now + 5 min. Match **without `LIKE`** (no wildcard injection): `left(u.email, 1) = :firstChar AND split_part(u.email, '@', 2) = :domain`, **joined with** `email_change_log.changed_at` in the window |

Unknown mode, a missing field or fields of two modes → `400 VALIDATION_ERROR`.

Response `200`:
```json
{
  "results": [ {
    "userId": "uuid", "emailMasked": "a***@gmail.com", "emailIsPrivateRelay": false,
    "createdAt": "…Z", "lastLoginAt": "…Z|null",
    "businessId": "uuid|null", "slug": "current-slug|null", "slugIsCurrent": true,
    "bookingEnabled": true, "contactPhoneMasked": "+99450***4567|null",
    "lastEmailChangeAt": "…Z|null", "deletionLockedUntil": "…Z|null",
    "linkedProviders": ["google"],
    "matchedBy": "current_email|previous_email|slug|phone|masked_email",
    "emailChangedAt": "…Z|null"
  } ],
  "accountDeleted": false,
  "truncated": false
}
```

Rules:
1. `email` mode returns (a) the account whose current `users.email` equals the input (`matchedBy = current_email`) and (b) every account with a row in `email_change_log` where `old_email_hash = PiiHasher.hash(normalized input)` — the input is normalized exactly as on the write to `email_change_log` (trim, then lower-case; one shared helper for both), otherwise ` Old@X.az ` would never match (`matchedBy = previous_email`, `emailChangedAt` = that row's `changed_at`). (b) covers scenario B/D: the thief already changed the email, the master writes from the old address. Rows older than 90 days are already deleted (SUP-T7), so (b) looks back at most 90 days.
2. `slug` mode: a slug whose `business_slugs.business_id IS NULL` → `results = []`, `accountDeleted = true`. A historical slug of a live business → that account with `slugIsCurrent = false`.
3. `lastEmailChangeAt` = `max(changed_at)` from `email_change_log` for the user; `deletionLockedUntil` = `lastEmailChangeAt + 7 days` if that is in the future, else `null` (same rule as SUP-T8).
4. `linkedProviders` = distinct `auth_identities.provider` of the user (`[]` until AUTH-02).
5. At most **10** results, ordered by `createdAt`; more → first 10 and `truncated = true`.
6. Nothing found → `200` with `results = []` (not `404`).
7. The response contains no full email, no full phone, no `display_name`. The slug is returned in full (it is public).
8. Audit (§5): action `find_email|find_slug|find_phone|find_masked`; `user_id` = the found user when exactly one result, else `NULL`; `outcome = ok`. The search value is never stored.

### 3.2 SUP-T2 `revoke-sessions`

`POST /internal/support/v1/accounts/{userId}/revoke-sessions` body `{"confirm": true|false}`

Preview response `200`: `{"userId", "preview": true, "activeFamilies": <int>, "devices": <int>}`.

Execute (`confirm: true`), same effect as «Bütün cihazlardan çıx» (release-1 §6.4 rule 8):
1. One DB transaction: `SessionService.revokeAllInDb(userId)` (`users.tokens_valid_after = now()`, `updated_at = now()`, all `devices` of the user deleted) + audit row (`revoke_sessions`, `ok`).
2. After commit: `SessionService.revokeAllInRedis(userId)` with retries after 100, 500, 2000 ms (as `LogoutAllService`).
3. Response `200`: `{"userId", "preview": false, "tokensValidAfter": "…Z", "devicesDeleted": <int>, "familiesRevoked": <int>, "redisCleanup": "ok|failed"}`.
4. Redis failure after all retries does **not** fail the command: `tokens_valid_after` already rejects every access token and every refresh family started before it (Verified: `JwtAuthenticationFilter`, `SessionService.refresh`). The response says `redisCleanup: "failed"`, log `ERROR support_revoke_redis_failed userId=…`; repeating the command finishes the cleanup.
5. The master's own limit `logoutall:user:{userId}` (3/h) is **not** applied or consumed.
6. Unknown `userId` → `404 NOT_FOUND`, nothing changed.

### 3.3 SUP-T3 `change-email`

`POST /internal/support/v1/accounts/{userId}/change-email` body `{"newEmail": "…", "confirm": true|false}`

Used for both «return the old email» (B, D) and «set a new email without the old mailbox» (C). The scenario is not a parameter: the runbook decides when it is allowed.

Validation (in this order, before any write):
1. `newEmail` normalized (trim, lower-case), format as `users_email_ck`, ≤ 254 chars → else `400 VALIDATION_ERROR {field: newEmail, code: invalid}`.
2. Unknown `userId` → `404 NOT_FOUND`.
3. Equal to the current `users.email` → `400 VALIDATION_ERROR {field: newEmail, code: same_as_current}`.
4. Used by another user → `409 EMAIL_TAKEN` (runbook B4: the master may have created a new empty account with that address; support resolves it first, e.g. by deleting the empty account through SUP-T4 after its own checks).

Preview response `200`: `{"userId", "preview": true, "currentEmailMasked", "newEmail", "newEmailIsPrivateRelay", "devices", "activeFamilies", "linkedProviders"}` — `newEmail` is the normalized address **in full** (exception to §2.4 rule 10: shown only in the loopback terminal so a typo is caught before `--confirm`; never logged, never in `support_actions`). The confirm response returns it masked.

Execute (`confirm: true`):
5. One DB transaction: `SELECT … FROM users WHERE id = ? FOR UPDATE`; `users.email = newEmail`, `email_verified_at = now()`, `email_is_private_relay = newEmail ends with @privaterelay.appleid.com`, `tokens_valid_after = now()`, `updated_at = now()`; insert into `email_change_log` (`old_email_hash = PiiHasher.hash(old)`, `new_email_hash = PiiHasher.hash(newEmail)`, `changed_at = now()`) — **SUP-T7**; delete **all** `devices` of the user; insert the audit row (`change_email`, `ok`). A unique violation on `users.email` → rollback → `409 EMAIL_TAKEN`, nothing changed.
6. After commit: `SessionService.revokeAllInRedis(userId)` with retries 100, 500, 2000 ms; failure → `redisCleanup: "failed"` (as §3.2 rule 4).
7. After commit, two emails in `users.locale` (`az|ru|en`); a send failure is logged (`WARN support_email_notice_failed userId=… target=old|new`) and does **not** fail the command:
   - to the **previous** address: existing template `email_changed_*` (release-1 §9) with `{newEmailMasked}` and `{supportEmail}`;
   - to the **new** address: new template `email_set_by_support_*` (§8).
8. Response `200`: `{"userId", "preview": false, "emailMasked": "<new, masked>", "changedAt": "…Z", "devicesDeleted", "familiesRevoked", "redisCleanup": "ok|failed", "noticeOld": "sent|failed", "noticeNew": "sent|failed", "deletionLockedUntil": "changedAt + 7 days"}`.
9. Consequences (Verified on PR #169): the new `email_change_log` row locks account deletion for 7 days — in the app (`409 DELETE_LOCKED_RECENT_EMAIL_CHANGE`) and in SUP-T4. A thief's unfinished in-app email change cannot complete: step 3 requires an active refresh token (`401 INVALID_REFRESH_TOKEN`).
10. Linked Google / Apple identities are **not** changed (they are found by `sub`). The response lists them (`linkedProviders`) so support can see a link created by a thief. Unlinking is out of scope here; AUTH-02 must add it to this command (§10, runbook §6.3, Leyla SUP F-3).
11. No limit of the in-app flow (`OTP_USER_DAILY`, per-address send limits) is applied; the support limit §2.4 rule 7 applies.

### 3.4 SUP-T6 `clear-phone`

`POST /internal/support/v1/accounts/{userId}/clear-contact-phone` body `{"phone": "+994…", "confirm": true|false}`

1. `phone` must match `^\+994[0-9]{9}$` → else `400 VALIDATION_ERROR {field: phone, code: invalid}`.
2. Unknown `userId` → `404 NOT_FOUND`.
3. The user owns no business, or the business `contact_phone IS NULL` → `409 NO_CONTACT_PHONE`.
4. `phone` ≠ current `contact_phone` → `409 PHONE_MISMATCH` (guards against the wrong account; the response does not reveal the current number beyond the masked form already returned by SUP-T1).
5. Preview `200`: `{"userId", "businessId", "preview": true, "contactPhoneMasked", "bookingEnabled"}`.
6. Execute: one transaction: `UPDATE businesses SET contact_phone = NULL, updated_at = now() WHERE id = :businessId AND contact_phone = :phone` (expected 1 row; 0 rows → rollback → `409 PHONE_MISMATCH`, a parallel change happened) + audit row (`clear_phone`, `ok`).
7. Response `200`: `{"userId", "businessId", "preview": false, "bookingAvailable": false}`. Online booking becomes unavailable automatically (`bookingReadiness.missing` contains `contact_phone`, release-1 §6.7); `booking_enabled` is not changed; the public page cache may show the old state for ≤ 60 s.
8. No email to the master is sent automatically (support writes runbook template T-15 by hand).

### 3.5 SUP-T4 `delete-account`

`POST /internal/support/v1/accounts/{userId}/delete` body `{"confirm": true|false}`

1. Unknown `userId` → `404 NOT_FOUND`.
2. Last email change younger than 7 days → `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE` with `details.lockedUntil` — in preview **and** execute. Support cannot bypass it (runbook §2).
3. Preview `200`: `{"userId", "preview": true, "businessId", "slug", "emailMasked", "linkedProviders", "counts": {"clients", "appointments", "services"}}` — counts only, no names.
4. Execute: new method `AccountDeletionService.deleteBySupport(userId)` = `requireNoRecentEmailChange` → `revokeStoredAppleTokens` (no-op until AUTH-02; after AUTH-02 it revokes the Apple token, release-1 §6.15 rule 3) → the same `delete(userId)` (businesses with FK cascades, `business_slugs.business_id → NULL`, `users` row; `email_change_log` rows go by `ON DELETE CASCADE`) → Redis cleanup with retries (refresh families, `otp:user:account_deletion:`, `otp:user:email_change:`, `logoutall:user:`). The audit row (`delete_account`, `ok`) is inserted **in the same transaction** as the delete.
5. Response `200`: `{"userId", "preview": false, "deletedAt": "…Z", "businessId", "redisCleanup": "ok|failed"}`.
6. Slugs stay reserved forever (D-76); the public page → `404 MASTER_NOT_FOUND` (cache ≤ 60 s).
7. No email is sent (the account email is gone; support answers per runbook T-5).
8. A repeated call for the same `userId` → `404 NOT_FOUND`.
9. The runbook rules «request from the account address», SPF/DKIM, «no B/D case in 14 days» and the «Bəli, silin» reply are process checks done by support before `--confirm`; the tool does not check them.

---

## 4. Mapping runbook → commands

| Runbook | Before (SQL) | After |
|---|---|---|
| §6.1 find by email / slug / phone / mask | 4 SQL queries | `find-email`, `find-slug`, `find-phone`, `find-masked` |
| §6.2 end sessions | SQL + `redis-cli DEL` | `revoke-sessions` |
| §6.3 return / change email | `read -s HMAC_SECRET`, openssl, SQL transaction, then §6.2 | `change-email` (HMAC, log, revoke, both emails in one command) |
| §6.4 delete | step 0 SQL, transaction, `redis-cli DEL` | `delete-account` |
| §6.6 remove phone | SQL | `clear-phone` |
| §6.5 impersonation stop-gap | SQL | unchanged (SQL) until SUP-T5 |

After release the runbook §6 is rewritten to these commands (task SUP-DOC, §9); SQL stays only as an emergency fallback when the backend is down.

---

## 5. SUP-T9: table `support_actions`

### 5.1 Schema — migration `V7__support_actions.sql`

(V2–V6 are taken by open PRs; V5 = `email_change_log`, PR #169.)

```sql
CREATE TABLE support_actions (
    id         uuid        NOT NULL,
    actor      varchar(32) NOT NULL,
    action     varchar(32) NOT NULL,
    user_id    uuid        NULL,
    ticket_no  varchar(10) NOT NULL,
    outcome    varchar(40) NOT NULL,
    at         timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT support_actions_pk PRIMARY KEY (id),
    CONSTRAINT support_actions_actor_ck  CHECK (actor ~ '^[a-z][a-z0-9_-]{1,31}$'),
    CONSTRAINT support_actions_action_ck CHECK (action IN ('find_email','find_slug','find_phone','find_masked',
        'revoke_sessions','change_email','clear_phone','delete_account')),
    CONSTRAINT support_actions_ticket_ck CHECK (ticket_no ~ '^[0-9]{4}-[0-9]{3,5}$'),
    CONSTRAINT support_actions_outcome_ck CHECK (outcome ~ '^[a-z]+$|^[A-Z][A-Z_]+$')
);
CREATE INDEX support_actions_user_idx ON support_actions (user_id, at);
CREATE INDEX support_actions_at_idx ON support_actions (at);
```

- **Operational, not forensic.** The table records what the tools did so the team can answer «who changed this account and under which ticket». It is not tamper-proof: the same people who run the tools can write to the database. It does not replace Render's own logs or the support journal.
- `user_id` has **no foreign key**: the row must survive the account deletion it records.
- `outcome` (added to the requested column list): `ok`, `preview`, or the error code that stopped the command (`EMAIL_TAKEN`, `PHONE_MISMATCH`, `NO_CONTACT_PHONE`, `DELETE_LOCKED_RECENT_EMAIL_CHANGE`, `NOT_FOUND`). Without it a refused attempt is invisible.
- The table is append-only for the application: the code has no `UPDATE` or `DELETE` on it except the retention job.

### 5.2 Retention

1. Rows are kept **2 years** (730 days), then deleted by a daily job at 03:50 Asia/Baku: `DELETE FROM support_actions WHERE at < now() - interval '730 days'` (pattern of `EmailChangeLogRetention`). ⚠️ Assumption S3: 2 years = runbook A2 (support journal); must match the Privacy Policy (lawyer, with Q-56).
2. Account deletion does **not** delete the rows (proof that support deleted the account on request). The row then holds a UUID that points to nothing; in backups ≤ 30 days.

### 5.3 What is written

1. One row per request that passed actor and ticket validation (§2.4 rule 4), for all commands, including `find` and previews.
2. Success of a changing command: the row is inserted **in the same transaction** as the change (no change without a row, no row without a change).
3. A command refused by a business rule (`409`, `404` for unknown `userId`, `400 same_as_current`): one row with `outcome` = error code, in its own transaction.
4. Not written: requests rejected for invalid actor / ticket / body format (no trustworthy actor or ticket), `429` (rate limited), `500`.
5. `user_id`: the target account; for `find` only when exactly one result, else `NULL`.

### 5.4 What must never be written

Email (full, masked or hashed), phone (full or masked), slug, `display_name`, search input, free-text reason or comment, codes, tokens, IPs, request or response bodies. The table has no column for any of them; a free-text column must not be added (it collects PII). Evidence (which letter, SPF/DKIM) stays in the private support journal (runbook §3), linked by `ticket_no`.

### 5.5 Access

Read only through SQL by the engineer (no command in R1). The support journal (runbook §3) stays the primary record of **why**; `support_actions` is the operational (not forensic, §5.1) record of **what was done, by whom, when**. The mandatory `INFO support_action` log line (§2.4 rule 11) duplicates each row in the hosting logs; refused requests are visible only there (`WARN support_rejected`).

---

## 6. Data model changes

| Change | Where |
|---|---|
| New table `support_actions` (§5.1), migration V7 | `specs/data-models.md` new §11b — added by the implementation task after PR #169 is merged (§11a `email_change_log` lives in that PR; editing data-models now would conflict) |
| No change to `users`, `businesses`, `devices`, `email_change_log` | — |
| New error codes `PHONE_MISMATCH`, `NO_CONTACT_PHONE` in `ErrorCode` | support port only; not in `specs/api.openapi.yaml` |
| New config: `SUPPORT_ENABLED`, `SUPPORT_PORT` (default 8081), `SUPPORT_ACTORS` | `application.yml`, `infra/.env.example`, `docs/ops/runbook.md` §1.2 (Qabil) |

The support endpoints are **not** part of the public contract and are not added to `specs/api.openapi.yaml`; this file is their contract.

---

## 7. Discrepancies / open points

1. ⚠️ **Runbook §2 says the engineer may be Rufat or Qabil and Tural may run SQL himself (A1).** With option E the actor list = people with Render access. Hobby allows 1 member, so today only Tural can open Shell; a personal login for the engineer requires Pro ($25/month). Recommendation: start on Hobby with `SUPPORT_ACTORS = tural`; move to Pro when a second person must act alone. Tural decides (S1, money).
2. **Render Shell / SSH — closed (S2, Qabil 22.12.2026):** paid instance (Starter+) only; dev on Free has no Shell → local Docker tests; SSH needs `~/.ssh` in the image and port 22 free.
3. **Notice to the "previous" address in scenario B.** In B/D the previous address is the thief's. It gets `email_changed_*` with the master's address masked (`m***@domain`). The thief already knows that address (he changed it from there), and all his sessions are revoked at the same moment. Recommendation: send it anyway (one rule for all scenarios, and in C it is the master's real old mailbox). ⚠️ Assumption S4.
4. **Runbook §6.3 sets `email_verified_at = now()`** for a support change; kept (support verified the mailbox by correspondence).
5. **Runbook §6.4 also deletes `slugchk:{userId}`**; `AccountDeletionService.cleanRedis` does not. It is a rate-limit key with its own TTL; harmless. Not added (keeps SUP-T4 = the in-app deletion).
6. **`outcome` column** is an addition to the requested `support_actions(id, actor, action, user_id, ticket_no, at)`. Needs Nigar's OK (S5).

---

## 8. User-facing texts (new email `email_set_by_support_*`)

| Key | AZ | RU | EN |
|---|---|---|---|
| `email_set_by_support_subject` | Sheasy hesabınızın e-poçtu bu ünvana dəyişdirildi | E-mail вашего аккаунта Sheasy изменён на этот адрес | The email of your Sheasy account was changed to this address |
| `email_set_by_support_body` | Dəstək xidmətinə müraciətiniz əsasında Sheasy hesabınızın e-poçtu bu ünvana dəyişdirildi. Bütün cihazlarda hesabdan çıxış edildi. Tətbiqdə bu ünvana göndərilən kodla daxil olun. Əgər dəstəyə müraciət etməmisinizsə, dərhal bizə yazın: {supportEmail}. | По вашему обращению в поддержку e-mail аккаунта Sheasy изменён на этот адрес. Выполнен выход на всех устройствах. Войдите в приложение по коду, который придёт на этот адрес. Если вы не обращались в поддержку, срочно напишите нам: {supportEmail}. | Following your request to support, the email of your Sheasy account was changed to this address. You were signed out on all devices. Sign in to the app with a code sent to this address. If you did not contact support, write to us right away: {supportEmail}. |

No code and no link in this email. ⚠️ AZ text not proofread by a native speaker (runbook A10).

---

## 9. Tasks

Order: SUP-T0 → (SUP-T9, SUP-T1, SUP-T2, SUP-T6 in parallel) → SUP-T3 → SUP-T4 → SUP-DOC. All depend on PR #169 (V5, `email_change_log`, `DELETE_LOCKED_RECENT_EMAIL_CHANGE`) merged into `main`. One task = one branch `feat/<id>-<slug>`; Ilgar's code is reviewed by Rufat; Leyla reviews SUP-T0, SUP-T3, SUP-T4 (auth, PII, sessions).

---

## 🎫 TASK: [SUP-T0] Add the loopback support port and the `sheasy-support` script — Rufat

### Context
Foundation for all support commands: a port reachable only from inside the backend container, actor/ticket checks, rate limit, audit writer.
### Scope
§2.4 rules 1–12, §2.5; `SupportPortGuardFilter` (HIGHEST_PRECEDENCE) and the separate `SecurityFilterChain`; global `STRICT_DUPLICATE_DETECTION`; `SUPPORT_*` config; Dockerfile comment «curl is used only by HEALTHCHECK» changed to «curl: HEALTHCHECK and /app/sheasy-support»; runtime user `app` gets a home directory with `~/.ssh` (mode `0700`) for Render SSH, nothing listens on port 22 in the image; on dev (Render Free, no Shell) the script is tested locally via `docker exec`; `support_actions` writer interface (table from SUP-T9 — do SUP-T9 first or in the same branch); `PHONE_MISMATCH`, `NO_CONTACT_PHONE` in `ErrorCode`; Dockerfile copies the script; `infra/.env.example`, `docs/ops/runbook.md` §1.2 updated.
### Business Rules
§2.4 rules 1–12, §2.5 rules 1–5.
### ✅ Acceptance Criteria
**Security**
- [ ] S-SEC-1 When a request to `/internal/support/v1/accounts/search` arrives on port 8080 → `404 NOT_FOUND`, nothing executed, no audit row.
- [ ] S-SEC-1a When a request to `/internal/support/v1/accounts/{userId}/delete` arrives on port 8080 with a **valid master JWT** and valid support headers → `404 NOT_FOUND`; the controller is not called (verified with a mock/spy), `RequestLoggingFilter` and the JWT filter did not run before the guard (filter order test), no audit row.
- [ ] S-SEC-1b When a request on the support port has `Host: evil.example:8081` or `Host: 127.0.0.1:8080` → `404 NOT_FOUND`, `WARN support_rejected reason=bad_host`; with `Host: localhost:8081` → served.
- [ ] S-SEC-1c When a body has `"confirm"` twice (any API endpoint and any support endpoint) → `400 VALIDATION_ERROR`, nothing executed.
- [ ] S-SEC-1d When the script gets an email containing `"`, `\`, a space inside or a control character → exit `2`, no request sent (check: no access-log line).
- [ ] S-SEC-1e When `change-email` gets two different email entries → `Emails do not match`, exit `2`, no request sent.
- [ ] S-SEC-1f When 101 support requests by two actors arrive within 60 min → the 101st → `429 RATE_LIMITED`; when a 6th executed `delete-account` within 24 h → `429 RATE_LIMITED`, nothing deleted.
- [ ] S-SEC-2 When the support connector starts → it is bound to `127.0.0.1` (test: socket address of the connector); `8081` is not in `EXPOSE` or in any compose `ports`.
- [ ] S-SEC-3 When a request on the support port carries `X-Internal-Key` = `WEB_INTERNAL_KEY` or a valid master JWT but no `X-Support-Actor` → `400 VALIDATION_ERROR {field: actor, code: required}`.
- [ ] S-SEC-4 When `/v1/me` or `/actuator/health` is requested on the support port → `404`.
- [ ] S-SEC-5 When `SUPPORT_ACTORS` is empty in profile `prod` or `stg` → startup fails with a config error naming `SUPPORT_ACTORS`.
- [ ] S-SEC-6 When any support request is processed → logs contain no full email or phone, no request body (test with `ListAppender`, as `LogbackConfigurationTest`).
**Validation**
- [ ] S-VAL-1 When `X-Support-Actor` is not in `SUPPORT_ACTORS` → `400 VALIDATION_ERROR {field: actor, code: not_allowed}`, no audit row.
- [ ] S-VAL-2 When `X-Support-Ticket` is missing or `2027-7` / `abc` → `400 VALIDATION_ERROR {field: ticket, code: required|invalid}`, no audit row.
**Core Logic**
- [ ] S-CORE-1 When an actor sends the 61st request within 60 min → `429 RATE_LIMITED` with `Retry-After`; another actor is not affected.
- [ ] S-CORE-2 When Redis is down → `500 INTERNAL_ERROR` (fail closed).
- [ ] S-CORE-3 Script: `sheasy-support find-email --actor tural --ticket 2027-001` asks for the email without echo, exits `0` on `200`, `1` on `4xx`, `2` on a missing `--ticket` (nothing sent), `3` when the port is closed; the email does not appear in `ps` output or `~/.bash_history` (bats or shell test).
### 🔗 Endpoints in Scope — none of its own (infrastructure for §3).
### 📎 Dependencies — PR #169 merged; SUP-T9 table.
### 🚫 Out of Scope — commands themselves (SUP-T1…T4, T6); admin UI; per-person credentials (option A).

---

## 🎫 TASK: [SUP-T9] Create `support_actions` with retention — Ilgar

### Context / Scope
§5: migration `V7__support_actions.sql`, retention job, `SupportActionLog.record(actor, action, userId, ticket, outcome)` (JdbcTemplate, joins the caller's transaction), `specs/data-models.md` §11b + change history row, `SchemaMigrationTest` updated.
### Business Rules — §5.1–§5.5.
### ✅ Acceptance Criteria
- [ ] A9-1 When migrations run on an empty DB → table, 4 checks and 2 indexes exist exactly as §5.1; no FK on `user_id`.
- [ ] A9-2 When an insert has `action = 'other'`, `ticket_no = 'x'` or `actor = 'Tural'` → DB rejects it (check constraint).
- [ ] A9-3 When the retention job runs → rows with `at` older than 730 days are deleted, a row 729 days old stays; log `support_actions_deleted rows=<n>`.
- [ ] A9-4 When a user is deleted → their `support_actions` rows stay.
- [ ] A9-5 When `record` is called inside a transaction that rolls back → no row remains.
### 📎 Dependencies — none (V7 number fixed).
### 🚫 Out of Scope — read command for the audit; export.

---

## 🎫 TASK: [SUP-T1] Add `find` (search account) — Ilgar

### Scope — §3.1 endpoint, script commands `find-email`, `find-slug`, `find-phone`, `find-masked`.
### Business Rules — §3.1 rules 1–8, §2.4 rules 9–10.
### ✅ Acceptance Criteria
**Validation**
- [ ] T1-V1 When `mode` is missing / unknown, or `email` and `phone` are both sent → `400 VALIDATION_ERROR`.
- [ ] T1-V2 When `phone = "0501234567"` or `"+994 50 123 45 67"` → `400 VALIDATION_ERROR {field: phone, code: invalid}`.
- [ ] T1-V3 When the masked window is 49 h, or `changedFrom ≥ changedTo` → `400 VALIDATION_ERROR {field: changedTo, code: invalid}`.
**Core Logic**
- [ ] T1-C1 When `mode=email` with ` Aynur@Gmail.com ` and the account email is `aynur@gmail.com` → 1 result, `matchedBy = current_email`, `emailMasked = "a***@gmail.com"`.
- [ ] T1-C2 When the account changed `old@x.az` → `new@y.az` 3 days ago and `mode=email, email=old@x.az` → the account with `matchedBy = previous_email`, `emailChangedAt` set, `deletionLockedUntil` = change + 7 days; the same result for `email = "  Old@X.AZ "`.
- [ ] T1-C9 When `mode=masked, firstChar=_` or `domain=%` / `x.az'` / `mail` → `400 VALIDATION_ERROR`; a domain with `_`/`%` characters never acts as a wildcard (the query has no `LIKE`).
- [ ] T1-C3 When `mode=slug` with a historical slug → the account, `slugIsCurrent = false`, `slug` = current slug.
- [ ] T1-C4 When `mode=slug` with the slug of a deleted account → `results = []`, `accountDeleted = true`.
- [ ] T1-C5 When `mode=phone` with the contact phone → the account, `contactPhoneMasked = "+99450***4567"`.
- [ ] T1-C6 When `mode=masked, firstChar=n, domain=mail.ru` and a change happened inside the window → the account with `matchedBy = masked_email`; a change outside the window → not returned.
- [ ] T1-C7 When 12 accounts match → 10 results ordered by `createdAt`, `truncated = true`.
- [ ] T1-C8 When nothing matches → `200`, `results = []`.
**Security / API contract**
- [ ] T1-S1 When any search returns → body contains no `@` address other than masked form `x***@domain`, no unmasked `+994` number, no `display_name` (assert by regex on the raw body).
- [ ] T1-S2 When a search runs → one `support_actions` row with `action = find_<mode>`, `outcome = ok`, `user_id` = the user if exactly 1 result else `NULL`; no column contains the input.
### 🔗 Endpoints — `POST /internal/support/v1/accounts/search` | support port.
### 🚫 Out of Scope — search by client data, by name, by device.

---

## 🎫 TASK: [SUP-T2] Add `revoke-sessions` — Ilgar

### Scope — §3.2 endpoint, script command.
### ✅ Acceptance Criteria
- [ ] T2-1 When called without `confirm` → `200 preview: true` with `activeFamilies`, `devices`; `tokens_valid_after`, devices and Redis unchanged; audit `outcome = preview`.
- [ ] T2-2 When called with `confirm: true` → `tokens_valid_after` = now, all devices deleted, `rt:user:{userId}` empty; response counts match; audit `revoke_sessions`, `ok`.
- [ ] T2-3 After T2-2 an access token issued before the call → `401` on `GET /v1/me`; the old refresh token → `401 INVALID_REFRESH_TOKEN`.
- [ ] T2-4 When Redis fails on all 4 attempts after commit → `200` with `redisCleanup: "failed"`, DB change kept, `ERROR support_revoke_redis_failed`; T2-3 still holds.
- [ ] T2-5 When the master already used «log out everywhere» 3 times this hour → the support command still succeeds; `logoutall:user:{userId}` counter unchanged.
- [ ] T2-6 When `userId` is unknown → `404 NOT_FOUND`, audit `outcome = NOT_FOUND`.
- [ ] T2-7 When `userId` is not a UUID → `400 VALIDATION_ERROR {field: userId}`.
### 📎 Dependencies — SUP-T0, SUP-T9. ### 🚫 Out of Scope — revoking a single device or family.

---

## 🎫 TASK: [SUP-T6] Add `clear-phone` — Ilgar

### Scope — §3.4 endpoint, script command.
### ✅ Acceptance Criteria
- [ ] T6-1 When `phone` is not `^\+994[0-9]{9}$` → `400 VALIDATION_ERROR {field: phone, code: invalid}`.
- [ ] T6-2 When the phone differs from `contact_phone` → `409 PHONE_MISMATCH`, nothing changed, audit `outcome = PHONE_MISMATCH`.
- [ ] T6-3 When `contact_phone` is `NULL` or the user has no business → `409 NO_CONTACT_PHONE`.
- [ ] T6-4 Preview → `200` with `contactPhoneMasked`, nothing changed.
- [ ] T6-5 Confirm → `contact_phone = NULL`, `booking_enabled` unchanged, `GET /v1/public/masters/{slug}` (after cache) shows `bookingAvailable = false`, audit `clear_phone`, `ok`.
- [ ] T6-6 When the master changes the phone between preview and confirm → confirm with the old phone → `409 PHONE_MISMATCH`.
- [ ] T6-7 Response and logs contain no unmasked phone.
### 📎 Dependencies — SUP-T0, SUP-T9. ### 🚫 Out of Scope — blocking the page (SUP-T5), notifying the master.

---

## 🎫 TASK: [SUP-T3] Add `change-email` — Rufat

### Scope — §3.3 endpoint, template `email_set_by_support_*` (§8) in `EmailTemplates`, script command. Reuse `SessionService`, `PiiHasher`, `EmailTemplates.emailChanged`; the DB part may share code with `EmailChangeService.apply`.
### ✅ Acceptance Criteria
**Validation**
- [ ] T3-V1 When `newEmail` is invalid or > 254 chars → `400 VALIDATION_ERROR {field: newEmail, code: invalid}`.
- [ ] T3-V4 Preview → response has `newEmail` in full; the backend log lines of that request and `support_actions` contain neither it nor its masked form.
- [ ] T3-V2 When `newEmail` equals the current email after normalization → `400 VALIDATION_ERROR {field: newEmail, code: same_as_current}`, audit `outcome = VALIDATION_ERROR`.
- [ ] T3-V3 When `newEmail` belongs to another user → `409 EMAIL_TAKEN` in preview and confirm; nothing changed; no email sent.
**Core Logic**
- [ ] T3-C1 Preview → `200` with masked current and new email, device and family counts; no row in `users`, `email_change_log`, `devices` changed; no email sent.
- [ ] T3-C2 Confirm → in one transaction: `users.email`, `email_verified_at`, `email_is_private_relay`, `tokens_valid_after` set; one `email_change_log` row with `old_email_hash` = HMAC of the old address and `new_email_hash` = HMAC of the new (equal to what `PiiHasher` gives); all devices deleted; audit `change_email`, `ok`.
- [ ] T3-C3 When the new email is `x@privaterelay.appleid.com` → `email_is_private_relay = true`.
- [ ] T3-C4 After confirm → old access token `401`, old refresh token `401 INVALID_REFRESH_TOKEN`; sign-in by code to the new address works and opens the same account.
- [ ] T3-C5 After confirm → the old address gets `email_changed_*` with `{newEmailMasked}`, the new address gets `email_set_by_support_*`, both in `users.locale` (test for az, ru, en).
- [ ] T3-C6 When one email send fails → `200`, `noticeOld|noticeNew = "failed"`, `WARN support_email_notice_failed`, the change stays.
- [ ] T3-C7 After confirm → `DELETE /v1/me` and `POST /v1/me/deletion-code` → `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE`; response `deletionLockedUntil` = `changedAt + 7 days`.
- [ ] T3-C8 When a DB unique violation happens at commit (parallel sign-up with that email) → `409 EMAIL_TAKEN`, whole transaction rolled back (no `email_change_log` row, no audit `ok` row).
- [ ] T3-C9 When an in-app email change of the same user is at step 3 → after the support change its `confirm` → `401 INVALID_REFRESH_TOKEN`.
**Security**
- [ ] T3-S1 Response, logs and `support_actions` contain no full email; `HMAC_SECRET` is never logged.
### 📎 Dependencies — SUP-T0, SUP-T9, PR #169. Leyla review. ### 🚫 Out of Scope — unlinking Google/Apple identities (after AUTH-02); the 7-day notice of scenario C (process, runbook C4).

---

## 🎫 TASK: [SUP-T4] Add `delete-account` — Rufat

### Scope — §3.5 endpoint, `AccountDeletionService.deleteBySupport(userId)`, script command.
### ✅ Acceptance Criteria
- [ ] T4-1 When the last email change is 6 days old → `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE`, `details.lockedUntil` = change + 7 days, in preview and confirm; nothing deleted; audit `outcome = DELETE_LOCKED_RECENT_EMAIL_CHANGE`.
- [ ] T4-2 When the last change is 7 days + 1 min old → allowed.
- [ ] T4-3 Preview → `200` with counts of clients, appointments, services; nothing deleted.
- [ ] T4-4 Confirm → `users` and business rows gone, all cascaded rows gone, `business_slugs` rows stay with `business_id = NULL`, Redis keys of §3.5 rule 4 gone; audit `delete_account`, `ok` with the `user_id` present after the deletion.
- [ ] T4-5 After confirm → `GET /v1/public/masters/{slug}` → `404 MASTER_NOT_FOUND`; registering a new business with the old slug → `409 SLUG_TAKEN`.
- [ ] T4-6 When the delete transaction fails → no audit `ok` row, nothing deleted.
- [ ] T4-7 Repeat for the same `userId` → `404 NOT_FOUND`.
- [ ] T4-8 `deleteBySupport` calls `revokeStoredAppleTokens` before `delete` (unit test with a spy), so AUTH-02 covers support deletion without another change.
### 📎 Dependencies — SUP-T0, SUP-T9, PR #169. Leyla review. ### 🚫 Out of Scope — bypass of the 7-day lock; soft delete; restore.

---

## 🎫 TASK: [SUP-DOC] Rewrite runbook §6 to the commands — Sergei

After SUP-T0…T4 are merged: runbook §6.1–§6.4, §6.6 → commands; SQL moves to an appendix «backend down»; §8 statuses. Leyla review (release-1 §8.2).

---

## 10. Assumptions (need confirmation)

| № | Assumption | Who confirms |
|---|---|---|
| S1 | Actor is declared and checked against `SUPPORT_ACTORS`. Hobby (1 member): `tural` only, engineer without own access. Pro ($25/month: unlimited members, mandatory 2FA, Shell audit log ≥ 90 days): `tural,<engineer>` with personal logins | **Tural (money, open)** |
| S2 | ~~Render Shell/SSH availability~~ — **Verified** by Qabil 22.12.2026: paid instance (Starter+) only; not on Free (dev → local Docker); SSH needs `~/.ssh`, port 22 free | closed |
| S3 | `support_actions` kept 2 years | lawyer via Q-56, Tural |
| S4 | In B/D the thief's address also receives `email_changed_*` | Nigar |
| S5 | Extra column `outcome` in `support_actions` | Nigar |
| S6 | Rate limits 60/hour per actor, 100/hour for all, 5 deletions/24 h for all; search ≤ 10 results; masked window ≤ 48 h | Nigar, Leyla |
| S7 | Preview by default, `--confirm` to execute, for all changing commands | Nigar |
| S8 | Render access only through **personal** logins (one per person in `SUPPORT_ACTORS`) with 2FA; no shared Render account or shared password. With two people this means Pro (S1) | Tural, Qabil |

Rules to carry into other documents (after this spec is accepted):
- **SSRF** (into `docs/SECURITY.md`): the backend never makes an outbound request to a URL taken from user input (master, client or support). Outbound hosts are fixed in configuration (email provider, FCM, Apple, Google, Turnstile). Reason: a request to `127.0.0.1:8081` from inside the backend would bypass the support port guard.
- **AUTH-02** (into its spec): when the email is changed by support (SUP-T3), Google / Apple identities linked to the account **must be unlinked** in the same operation, so a thief's linked Google cannot sign in again after the email is returned (runbook §6.3, Leyla SUP F-3).

## 11. Out of Scope

- SUP-T5 (business block flag), SUP-T7/T8 (PR #169).
- Admin UI, web panel, per-person credentials, TOTP (option A).
- Unlinking Google / Apple identities; Apple token revocation itself (AUTH-02).
- Impersonation stop-gap (runbook §6.5) — stays SQL.
- Reading `support_actions` through a command; exports; reports.
- Process checks of the runbook (address, SPF/DKIM, 14-day rule, «Bəli, silin») — done by people.
- Changes to the public API contract (`specs/api.openapi.yaml`).

## 12. Test cases for Idrak (QA)

Environment: dev/stg backend with Mailpit, shell into the container (`docker exec` locally, Render Shell on stg). Data: users U1 (with business, phone `+994501234567`, 2 devices, 2 sessions), U2 (other email), U3 (email changed 3 days ago), U4 (email changed 8 days ago).

| # | Steps | Expected |
|---|---|---|
| TC-01 | From the host: `curl http://<stg-host>/internal/support/v1/accounts/search` and `curl http://127.0.0.1:8080/internal/support/...` inside the container | `404` both |
| TC-02 | `ss -ltn` in the container | `127.0.0.1:8081` listening, not `0.0.0.0:8081` |
| TC-03 | `sheasy-support find-email --actor nobody --ticket 2027-001` | `ERROR VALIDATION_ERROR` (actor), exit 1, no audit row |
| TC-04 | `find-email` without `--ticket` | usage error, exit 2 |
| TC-05 | `find-email` U1 email with capitals/spaces | U1, masked email, masked phone, exit 0 |
| TC-06 | `find-email` with U3's **old** email | U3, `matchedBy = previous_email`, `deletionLockedUntil` set |
| TC-07 | `find-slug` of U1's old slug, then of a deleted account's slug | U1 `slugIsCurrent=false`; `accountDeleted=true` |
| TC-08 | `find-phone` `0501234567` | `VALIDATION_ERROR` |
| TC-09 | `find-masked` window 49 h | `VALIDATION_ERROR` |
| TC-10 | `revoke-sessions --user U1` (no confirm), then with `--confirm` | preview unchanged state; then app on both devices logged out on next request, no push to U1 devices |
| TC-11 | `change-email --user U1` with U2's email | `EMAIL_TAKEN`, no Mailpit mail |
| TC-12 | `change-email --user U1` with a new free email, `--confirm` | 2 mails in Mailpit (old: `email_changed`, new: `email_set_by_support`) in U1 locale; U1 apps logged out; sign-in with new email opens U1 data |
| TC-13 | After TC-12: delete in the app | `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE` |
| TC-14 | `delete-account --user U3 --confirm` | `DELETE_LOCKED_RECENT_EMAIL_CHANGE` with `lockedUntil` |
| TC-15 | `delete-account --user U4` preview, then `--confirm` | counts; then account gone, public page 404, slug not reusable |
| TC-16 | `clear-phone --user U1` with a wrong phone, then right phone `--confirm` | `PHONE_MISMATCH`; then public page «online qeyd qəbul etmir», `booking_enabled` still true |
| TC-17 | 61 commands in a row by one actor | 61st → `RATE_LIMITED` |
| TC-18 | `SELECT * FROM support_actions` after TC-03…TC-17 | one row per valid request; outcomes `ok`/`preview`/error codes; no email, phone or slug anywhere; TC-03, TC-04, TC-17-61st not recorded |
| TC-19 | `grep -E '[a-z0-9._%+-]+@[a-z0-9.-]+' ` on backend logs of the run, excluding `x***@` forms; `grep '+99450123'` | no matches |
| TC-20 | After TC-12 check `history` in the shell and `ps` during a running command | no email or phone visible |
