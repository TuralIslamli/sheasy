## 🎫 TASK: [PROFILE-06] Rework the V1 baseline schema: email accounts, business workspace, entitlements, events

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (schema of `users` / `auth_identities`) · Created 2026-11-29 (D-56, D-59)

### Context
D-56 removes SMS and passwords; D-59 makes every piece of business data belong to a **business** (workspace with members and roles), adds entitlements for future paid add-ons and an events table for future analytics. `V1__baseline.sql` is in `main` but has not been applied to any shared database, so it is rewritten in place now — before AUTH-01 — while it costs one migration file instead of a data migration later. The API stays "one master" (`/v1/me/...`).

### Scope
- Rewrite `apps/backend/src/main/resources/db/migration/V1__baseline.sql` to `specs/data-models.md` §1–§13 (15 tables); the exact change list is data-models §16.
- Adjust AUTH-00 code to the new schema and config.
- Service-layer building blocks used by all later tasks: `BusinessContext`, `EntitlementService` + `Feature`, `DomainEventPublisher`.
- No endpoints.

### Flow
Startup → Flyway applies the rewritten V1 on an empty DB → schema test → request → JWT filter (user + `tokens_valid_after`) → `BusinessContext` resolves `businessId` for business endpoints (from PROFILE-01 on).

### Business Rules
1. Schema exactly as `specs/data-models.md` §1–§13, including all CHECKs, unique and partial indexes, FK actions (`ON DELETE CASCADE` to `businesses` everywhere except `business_slugs.business_id` `SET NULL` and `domain_events.actor_user_id` `SET NULL`), and the deferrable FK `businesses.slug → business_slugs.slug`.
2. Naming: tables `users`, `auth_identities`, `businesses`, `business_members`, `business_slugs`, `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `devices`, `business_entitlements`, `domain_events`; column `business_id` (no `master_id` anywhere); constraint prefix = table name (e.g. `businesses_contact_phone_ck`, `appointments_business_fk`).
3. The file stays `V1__baseline.sql` (no V2). Local databases are recreated (`docker compose -f infra/docker-compose.dev.yml down -v`); the PR description says so for every developer.
4. AUTH-00 code follow-ups: `UserEntity.passwordChangedAt` → `tokensValidAfter` (column `tokens_valid_after`); `UserRepository.findPasswordChangedAtById` → `findTokensValidAfterById`; `JwtAuthenticationFilter`: reject when `iat` < `tokens_valid_after` truncated to seconds; Javadoc/comments updated; existing filter tests renamed accordingly.
5. Config: remove `SMS_PROVIDER`, `SMS_DAILY_CAP` and `sms.*` from `application*.yml` and from `RequiredConfigGuard`; add `EMAIL_PROVIDER` (`stub` in dev/test; required in stg/prod), `EMAIL_PROVIDER_API_KEY` (secret, required in stg/prod unless provider is `stub`), `EMAIL_FROM` (default `Sheasy <no-reply@sheasy.az>`), `EMAIL_DAILY_CAP` (default `500`), `SUPPORT_EMAIL` (required in stg/prod), `GOOGLE_CLIENT_IDS` (required in stg/prod), `APPLE_BUNDLE_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY`, `APPLE_TOKEN_ENC_KEY` (secrets: no default in stg/prod; startup fails without them). `OTP_PEPPER`, `HMAC_SECRET`, `ALLOWED_MOBILE_PREFIXES` (now only for the client phone of online bookings), `TERMS_VERSION`, `PRIVACY_POLICY_VERSION` stay.
6. Log masking: add an email masker (`a***@gmail.com`: first char of the local part + `***` + `@` + domain) to `PiiMasker` and the safety net for logged string values; `email`, `newEmail`, `idToken`, `identityToken`, `authorizationCode`, `rawNonce` added to the sensitive field list (`logback-spring.xml`, `MaskingMessageJsonProvider`), next to the existing ones; `password`, `newPassword`, `verificationToken` may stay in the list (harmless).
7. `BusinessContext`: request-scoped; `currentBusinessId()` = the `business_id` of the caller's single membership (R1 invariant: exactly one, role `owner`); no membership → `401 UNAUTHORIZED` (treated like a deleted user); `currentRole()` returns `owner`. Business repositories take `businessId`, never `userId`.
8. `EntitlementService`: `isEnabled(businessId, Feature)` → row in `business_entitlements` with `valid_from ≤ now < coalesce(valid_until, ∞)` → its `enabled`; else `Feature.defaultEnabled`. `limit(businessId, Feature)` → row `limit_value` or `Feature.defaultLimit` (nullable). `Feature` enum is empty in production code in R1 (D-45: nothing gated); tests use a test-only feature.
9. `DomainEventPublisher.publish(businessId, actorUserId, eventType, entityId, properties)`: inserts into `domain_events` in the caller's transaction (`Propagation.MANDATORY` — calling outside a transaction is a programming error); validates `eventType` against the catalog (data-models §13) and `properties` keys against the per-type allow-list → unknown type or key → `IllegalArgumentException` (500 in tests, never in production paths).
10. Defaults stay: `language = az`, `timezone = Asia/Baku`, `subscription_tier = free` (now on `businesses`).

### ✅ Acceptance Criteria
**Validation**
- [ ] Inserting a `users` row with `email = 'Aynur@gmail.com'` (upper case) or `'aynur@'` fails on `users_email_ck`.
- [ ] Inserting a `businesses` row with `contact_phone = '+99450123456'` (8 digits) fails on `businesses_contact_phone_ck`; `NULL` and `'+994121234567'` succeed.
- [ ] Inserting a second `business_members` row with `role = 'owner'` for the same business fails; a row with `role = 'manager'` fails on the role check.
- [ ] Inserting a second `auth_identities` row with the same `(provider, provider_subject)` fails; with `provider = 'facebook'` fails.
- [ ] Inserting `domain_events` with `event_type = 'Booking-Created'` fails on the check.

**Core Logic**
- [ ] When the app starts on an empty DB, Flyway creates exactly the 15 tables of data-models §16 row 9, and no table or column contains `master` or `phone_number` except `clients.phone_number` (schema test over `information_schema`).
- [ ] When a business is deleted, then its rows in `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `business_members`, `business_entitlements`, `domain_events` are gone and its `business_slugs` rows remain with `business_id IS NULL`.
- [ ] When a user is deleted, then `auth_identities`, `devices` and `business_members` rows of that user are gone; `domain_events.actor_user_id` of that user becomes `NULL` where the business still exists.
- [ ] When a token's `iat` is earlier than `users.tokens_valid_after`, then any authenticated route → `401 UNAUTHORIZED`; with `iat` equal (same second) → allowed.
- [ ] `BusinessContext.currentBusinessId()` returns the membership's business for a user with one owner membership; a user without membership → `401 UNAUTHORIZED`.
- [ ] `EntitlementService.isEnabled` returns the test feature's default without a row; `true`/`false` from a valid row; the default again when `valid_until` is in the past.
- [ ] `DomainEventPublisher.publish` inside a rolled-back transaction leaves no row; outside a transaction throws; with a property key not in the allow-list throws.

**Error Handling**
- [ ] When the `prod` profile starts without `EMAIL_PROVIDER`, `GOOGLE_CLIENT_IDS`, `APPLE_PRIVATE_KEY` or `APPLE_TOKEN_ENC_KEY`, then the app fails to start naming the missing key; `SMS_PROVIDER` is no longer required.

**Security**
- [ ] A log-capture test logging `kv("email", "aynur@gmail.com")` and a free-text message containing `aynur@gmail.com` finds `a***@gmail.com` and never the full address.
- [ ] `apple_refresh_token_enc` and `email` are in the sensitive field list.

**API Contract**
- [ ] The OpenAPI diff step in CI runs against `specs/api.openapi.yaml` 0.4.0 (no endpoint added by this task).

### 🔗 Endpoints in Scope
None (schema, configuration, service-layer building blocks).

### 📎 Dependencies
AUTH-00 (merged), TECH-01 (Spring Boot upgrade, D-52) — can go before or after; must go before AUTH-01.

### 🚫 Out of Scope
- Any auth endpoint (AUTH-01, AUTH-02, AUTH-03).
- Endpoints for members, roles, invitations, business switching, entitlements, events (future salon level / analytics).
- Data migration (no data exists).
