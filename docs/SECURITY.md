# Security

Status: draft.

## Scope

Sheasy handles PII including phone number, name, email, appointments, and payment/subscription metadata.

## Required Controls

- Secrets only through environment variables or platform secret stores.
- Passwords hashed with bcrypt cost 12.
- JWT access tokens expire after 15 minutes.
- Refresh tokens expire after 30 days and are stored server-side in Redis.
- OTP codes expire after 5 minutes.
- Rate limiting on auth, OTP, public booking, and payment endpoints.
- PII masked in logs and Sentry.
- No stack traces returned to clients.
- CORS restricted by environment.
- Mobile tokens stored in Keychain/Keystore through `flutter_secure_storage`.
- Web server-side secrets must not enter the client bundle.

## Release Requirements

- Privacy Policy published.
- Terms published.
- Delete account flow works.
- App Store App Privacy Details and Google Play Data Safety match Privacy Policy.
- Dependency scanning reviewed.

