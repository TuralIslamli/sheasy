# Sheasy Flutter Spec

Status: draft.

## Stack

- Flutter 3.22+
- Dart 3.4+
- Riverpod 2
- Dio
- Hive
- freezed
- go_router
- intl
- flutter_secure_storage

## Architecture

Feature-first structure:

```text
lib/
  core/
  features/
    auth/
    home/
    calendar/
    finance/
    clients/
    settings/
    bir_click/
  l10n/
  main.dart
```

## Rules

- No hardcoded user-facing strings.
- No hardcoded colors in widgets.
- Use design tokens from `packages/design-tokens`.
- API models must match `specs/api.openapi.yaml`.
- Store tokens only in secure storage.
- Support AZ, RU, EN.
- Support light and dark themes.

## MVP Screens

- A1 Splash
- A2 Welcome
- A3 Phone Login
- A4 OTP
- A5 Profile Setup
- A6 Profession Setup
- A7 Permissions
- M1 Home
- M2 Calendar
- M3 Appointment Create/Edit
- M4 Clients
- M5 Client Detail
- M6 Services
- M7 Finance
- M8 Settings
- M9 Subscription
- M10 Public Booking Setup
- M11 Voice Appointment
- M12 Notifications
- M13 Support

