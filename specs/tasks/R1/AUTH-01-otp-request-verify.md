## 🎫 TASK: [AUTH-01] Implement SMS OTP request and verification

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (required) · Updated 2026-11-29 (D-48)

### Context
Masters confirm their phone by a 6-digit SMS code at registration and at password reset. The OTP step issues a short-lived verification token that the next step consumes.

### Scope
- `POST /v1/auth/otp/request`, `POST /v1/auth/verify-otp`.
- SMS provider abstraction (`SmsSender`) with `stub` (dev/test) and `localsms` (LocalSMS.az, ADR-0005) implementations; Twilio fallback is out of scope.
- Redis storage per `specs/data-models.md` §10.

### Flow
1. `POST /otp/request {phoneNumber, purpose, locale}` → checks → generate code → store hash → send SMS → `202 {challengeId, expiresInSeconds: 300, resendAvailableInSeconds: 60}`.
2. `POST /verify-otp {challengeId, code}` → compare → `200 {verificationToken, expiresInSeconds: 900, legal: {termsVersion, privacyPolicyVersion}}`.

### Business Rules
1. `phoneNumber` matches `^\+994[0-9]{9}$` (else `400 VALIDATION_ERROR`) and the 2 digits after `+994` are in config `ALLOWED_MOBILE_PREFIXES` (default `10,50,51,55,60,70,77,99`, D-48); else `400 PHONE_NOT_ALLOWED`. The list is read from configuration, not hard-coded.
2. Code: 6 digits from `SecureRandom`, leading zeros allowed; stored as SHA-256(code + `OTP_PEPPER` + challengeId); TTL 300 s.
3. SMS text by `locale`: AZ «Sheasy kodunuz: {code}. Kodu heç kimə deməyin.» · RU «Ваш код Sheasy: {code}. Никому его не сообщайте.» · EN «Your Sheasy code: {code}. Do not share it with anyone.»
4. Resend cooldown 60 s per phone + purpose → `429 OTP_RESEND_TOO_EARLY` with `Retry-After` = remaining seconds. A new challenge invalidates the previous one for the same phone + purpose.
5. Max 3 SMS per phone per rolling 60 min (all purposes) → `429 OTP_SEND_LIMIT` with `Retry-After`.
6. Max 10 OTP requests per IP per rolling 60 min → `429 RATE_LIMITED` (D-48).
7. `purpose=registration` and phone exists in `users` → `409 PHONE_ALREADY_REGISTERED`, no SMS, counts toward rule 6 only (accepted, D-48).
8. `purpose=password_reset` and phone not registered → `202` with a valid-looking challenge stored with flag `fake=true`; no SMS; counts toward rules 4–6; any code → `400 OTP_INVALID`.
9. Verify: unknown or expired challenge → `400 OTP_EXPIRED`. Wrong code → `400 OTP_INVALID` with `details.attemptsLeft` (2, 1). 3rd wrong code → challenge deleted, lock 300 s for phone + purpose → `429 OTP_ATTEMPTS_EXCEEDED` with `Retry-After: 300`. While locked, verify for any challenge of that phone + purpose → `429 OTP_ATTEMPTS_EXCEEDED`; request → `429 OTP_ATTEMPTS_EXCEEDED`.
10. Correct code → challenge deleted (single use); `verificationToken` = 32 random bytes base64url; stored as SHA-256 hash with `{phone, purpose}`, TTL 900 s.
11. Comparison of code hashes uses constant-time equality.
12. Global daily SMS cap (D-48): Redis counter `otp:sms:global:{yyyy-MM-dd}` (local date Asia/Baku, TTL 48 h), incremented only after the provider accepted an SMS. If counter ≥ `SMS_DAILY_CAP` (default 300) before sending → `429 RATE_LIMITED`, `Retry-After` = seconds until the next local midnight (≥ 1); no SMS; the challenge is not created. Fake reset challenges (rule 8) do not touch the counter.
13. Alerts: when the counter first reaches `ceil(SMS_DAILY_CAP × 0.5)` on a day → log `WARN sms_daily_cap level=50`; when it reaches `SMS_DAILY_CAP` → `ERROR sms_daily_cap level=100`; each at most once per local day (flag keys `otp:sms:global:alert:{date}:{level}`).
14. Metric `otp_request_total{purpose, result}`, `result ∈ {sent, registered_conflict, fake_reset, rejected}` (rejected = any 4xx/429 other than 409).
15. Verify response includes `legal = {termsVersion: TERMS_VERSION, privacyPolicyVersion: PRIVACY_POLICY_VERSION}` from config (for both purposes).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `phoneNumber` = `+99450123456` (8 digits), then `400 VALIDATION_ERROR` (`details.fields[0].field = phoneNumber`).
- [ ] When `phoneNumber` = `+994121234567` (landline 12), then `400 PHONE_NOT_ALLOWED`.
- [ ] When `purpose` = `login`, then `400 VALIDATION_ERROR`.
- [ ] When `code` = `12a456` or 5 digits, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When a new phone requests `registration`, then `202` with `expiresInSeconds = 300`, `resendAvailableInSeconds = 60` and the stub SMS sender receives exactly one message.
- [ ] When the correct code is verified within 300 s, then `200` with `verificationToken`, `expiresInSeconds = 900`, and `legal.termsVersion` / `legal.privacyPolicyVersion` equal to config; verifying the same challenge again → `400 OTP_EXPIRED`.
- [ ] When `registration` is requested for a registered phone, then `otp_request_total{purpose=registration, result=registered_conflict}` increases by 1.
- [ ] When the code is verified after 300 s, then `400 OTP_EXPIRED`.
- [ ] When a second request is made 61 s after the first, then the first challenge's correct code → `400 OTP_EXPIRED` and the second works.
- [ ] When `password_reset` is requested for an unregistered phone, then `202`, no SMS sent, and verify with any code → `400 OTP_INVALID`.

**Error Handling**
- [ ] When the request is repeated within 60 s, then `429 OTP_RESEND_TOO_EARLY` with `Retry-After` ≤ 60.
- [ ] When a 4th SMS is requested for one phone within 60 min, then `429 OTP_SEND_LIMIT`.
- [ ] When an 11th request comes from one IP within 60 min, then `429 RATE_LIMITED`.
- [ ] When `registration` is requested for a registered phone, then `409 PHONE_ALREADY_REGISTERED` and no SMS is sent.
- [ ] When wrong codes are sent: 1st → `400 OTP_INVALID` `attemptsLeft=2`; 2nd → `attemptsLeft=1`; 3rd → `429 OTP_ATTEMPTS_EXCEEDED` `Retry-After: 300`; then the correct code → `429 OTP_ATTEMPTS_EXCEEDED`.
- [ ] When the SMS provider fails, then `503`-class is not exposed: `500 INTERNAL_ERROR`, the challenge is deleted and the send does not count toward rule 5 or rule 12.
- [ ] With `SMS_DAILY_CAP=4` and 4 SMS already sent today (different phones and IPs), the 5th request → `429 RATE_LIMITED` with `Retry-After` = seconds to local midnight, and the stub sender receives nothing.
- [ ] With `SMS_DAILY_CAP=4`, sending the 2nd SMS of the day logs exactly one `sms_daily_cap level=50`, the 4th exactly one `level=100`; further requests that day log no new alert.
- [ ] A fake `password_reset` challenge (unregistered phone) does not increase the global counter.
- [ ] When `ALLOWED_MOBILE_PREFIXES=50` (config only), then `+994551234567` → `400 PHONE_NOT_ALLOWED`.

**Security**
- [ ] OTP code is not present in logs, Redis values, or API responses (log-capture + Redis scan test).
- [ ] Redis keys contain no raw phone (HMAC only).
- [ ] `verificationToken` is stored only as hash.

**API Contract**
- [ ] Responses validate against `OtpChallengeResponse`, `OtpVerificationResponse`, `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/auth/otp/request | No |
| POST | /v1/auth/verify-otp | No |

### 📎 Dependencies
- AUTH-00. SMS contract with LocalSMS.az (Q-14, ADR-0005) for staging/prod; dev uses `stub`. Real SMS sending requires Tural's consent (CLAUDE.md).

### 🚫 Out of Scope
- Account creation and password reset (AUTH-02, AUTH-03).
- Twilio fallback; delivery reports; voice OTP; SMS autofill formats (`@sheasy.az #code`, Android SMS Retriever) — optional later.
- Alert delivery channel (R1-06).
