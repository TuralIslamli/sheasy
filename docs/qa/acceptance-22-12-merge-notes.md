# Acceptance 22.12 — integration branch merge notes

Branch `chore/acceptance-22-12` from `origin/main` (ae6928a). One line per merge.

- #152 feat/FB-09-fitness-sectors — no conflicts. Adds V3__sectors_fitness_yoga_pilates.sql, OpenAPI 0.5.0 → 0.6.0.
- #137 docs/fb-05-custom-service — conflict: specs/api.openapi.yaml (info.version/description; both branches 0.5.0 → 0.6.0). Resolved: 0.7.0, description names 0.6.0 = FB-09 sectors, 0.7.0 = FB-05 publicVisible; all FB-05 schema changes auto-merged. Migrations V1 untouched, V2__services_public_visible + V3__sectors both present. ServiceResponse.java javadoc 0.6.0 → 0.7.0.
- #146 feat/BOOK-03-online-booking-count — conflicts: specs/api.openapi.yaml (version + changelog block), backend ProfileRepository.java (adjacent edits). Resolved: OpenAPI 0.8.0 (third contract change after 0.6.0 FB-09 and 0.7.0 FB-05), FB-09 and BOOK-03 changelog blocks both kept; ProfileRepository keeps BOOK-03 countOnlineBookings() and FB-05 hasActiveService() with public_visible.
- #135 docs/fb-02-legal-in-app — conflict: apps/mobile/pubspec.yaml (flutter.assets). Resolved: union, both assets/google_fonts/ (main) and assets/legal/ (FB-02). .arb auto-merged, JSON valid, no duplicate keys.
- #140 feat/FB-01-app-icon — conflicts (add/add binary): android/app/src/main/res/mipmap-{m,h,xh,xxh,xxxh}dpi/ic_launcher.png (main/MOB-07 had the default Flutter icon). Resolved: FB-01 Sheasy icons (theirs); AndroidManifest @mipmap/ic_launcher unchanged, adaptive icon XML and debug DEV variant from FB-01 merged cleanly.
- #143 feat/FB-06-client-from-contacts — conflicts: android/.../GeneratedPluginRegistrant.java (modify/delete), test/features/appointment_form/appointment_form_test.dart. Resolved: GeneratedPluginRegistrant removed (main/MOB-07 gitignores it, it is generated); test helper api() takes both FB-05 `more` services and FB-06 `clients/clientsFail/saveFail`, all tests of both kept. pubspec.lock auto-merged, `pub get --enforce-lockfile` OK; .arb union OK.
- #144 feat/FB-04-common-break — no conflicts (.arb auto-merged, valid, no duplicate keys).
