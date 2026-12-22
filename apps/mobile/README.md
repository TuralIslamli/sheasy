# Mobile

Flutter mobile app will be scaffolded here in Phase 2.

Planned source root:

```text
lib/
  core/
  features/
  l10n/
  main.dart
```


## Run (UI-20)

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # freezed / json models
# local backend (scripts/run-backend-local.sh), iOS simulator:
flutter run --dart-define=API_BASE_URL=http://localhost:8080
# same, Android emulator (debug allows http only to 10.0.2.2 / localhost):
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
# UI work on mocks (debug only, ignored in release):
flutter run --dart-define=USE_MOCKS=true
```

`API_BASE_URL` is the host only (OpenAPI paths include `/v1`); default `https://api.sheasy.az`.

Mock codes (`USE_MOCKS=true`): `123456` signs in an existing master, `111111` a new one (onboarding); any other code is `OTP_INVALID`.

## Tests

```bash
flutter analyze
flutter test
```

Golden reference images are generated on macOS (`flutter test --update-goldens`); golden tests are expected to fail on other platforms.

