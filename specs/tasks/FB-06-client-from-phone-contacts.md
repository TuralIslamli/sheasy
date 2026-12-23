## 🎫 TASK: [FB-06] Pick the client from phone contacts in the appointment form

Owners: mobile **Ivan** (new native plugin) · security review **Leyla** (new library, PII) · QA **Idrak**
Complexity: mobile **S**, backend **none**
OpenAPI: `specs/api.openapi.yaml` **0.5.x** unchanged

### Context

Tural's feedback (FB-06): most clients of a master are already in the phone's contacts. Typing the name and number again in «Müştəri» is slow and gives typos. The master wants to pick the contact. D-105: only through the **system contact picker** (iOS `CNContactPickerViewController`, Android `Intent.ACTION_PICK`), with **no permission to read the whole address book** and no bulk import.

### User story

As a master creating or editing an appointment, I tap «Kontaktlardan seç» in «Müştəri», choose a person and their number in the phone's own contact picker, and the name and number are filled in. If I already have a client with this number, that client is used, and no duplicate is created.

### Current state (observed in code, 18.12.2026)

- `ClientPicker` (`apps/mobile/lib/features/appointment_form/presentation/client_picker.dart`) has 3 states: search field (empty) → result rows + «Yeni müştəri: «q»»; `ExistingClient` (row with ✕); `NewClient` card (name 2–60 + optional phone `+994` 9 digits).
- Save: `ExistingClient` → `clientId`; `NewClient` → `client: {name, phoneNumber?: "+994"+9 digits}` on `POST /v1/appointments` (and `PATCH`).
- **Backend already prevents duplicates by phone.** APPT-01 rule 1 + CLIENT-01 rule 1: `client` is find-or-create by `(business_id, phone_number)`; an existing client with that phone is linked and its name is **not** overwritten; unique index + re-read on race (CLIENT-01 rule 2).
- Client search `GET /v1/clients?query=` matches phone digits when the query has ≥ 3 digits (CLIENT-01 rule 5).
- `phoneDigits()` (`features/onboarding/domain/profile_format.dart`) cuts any input to 9 digits. It is fine for typing but **unsafe for contacts**: `+7 916 123 45 67` would become `791612345` — a wrong Azerbaijani number. FB-06 needs a strict normaliser.
- No contacts library; no `READ_CONTACTS` in `AndroidManifest.xml`, no `NSContactsUsageDescription` in `Info.plist` (checked).

### Decision

Mobile only. The picked contact becomes either `ExistingClient` (when a client with the same normalised phone is found) or a prefilled `NewClient`; saving uses the existing request bodies. Backend find-or-create by phone is the second safety net (offline search, races).

**Library: `flutter_native_contact_picker`, pinned to exactly `0.0.11`.**

Checked on pub.dev and in the package sources of 0.0.11 and 0.0.13 (18.12.2026):

| Item | Finding |
|---|---|
| Versions | latest `0.0.13` (19.10.2026) needs Flutter ≥ 3.44 / Dart ^3.12; `0.0.12` needs Flutter ≥ 3.41. Our CI uses Flutter **3.38.x** (`.github/workflows/mobile-ci.yml`), so the newest usable version is **`0.0.11`** (08.10.2025, Flutter ≥ 3.3, Dart ^3.5.3). Upgrade to 0.0.13 when CI moves to Flutter ≥ 3.44 (same native code for picking; 0.0.12–0.0.13 add SPM and AGP 9 build fixes). |
| Android | `Intent(Intent.ACTION_PICK)` with `type = ContactsContract.CommonDataKinds.Phone.CONTENT_TYPE`; reads only the returned URI (`DISPLAY_NAME`, `NUMBER`) via the temporary read grant the picker gives. Plugin `AndroidManifest.xml` is empty — **no `READ_CONTACTS`**, nothing merged into our manifest. compileSdk 36, minSdk 21. |
| iOS | `CNContactPickerViewController` with `displayedPropertyKeys = [CNContactPhoneNumbersKey]`; `selectPhoneNumber()` uses `didSelect contactProperty`. The picker runs out of process; Apple does not require Contacts authorization or `NSContactsUsageDescription` for it. |
| API | `FlutterNativeContactPicker().selectPhoneNumber()` → `Contact?` with `fullName`, `selectedPhoneNumber`, `phoneNumbers`; `null` on cancel. |
| Licence / publisher | BSD-3-Clause; "unverified uploader" on pub.dev; ~74k downloads, 82 likes; 7 open issues. |
| Rejected | `flutter_native_contact_picker_plus` (example requests `Permission.contacts`); `flutter_contacts` and `contacts_service` (read the whole address book with permission — against D-105). |

For Leyla: (1) iOS `selectPhoneNumber` also returns **all** numbers of the chosen contact in `phoneNumbers`; the app must use only `selectedPhoneNumber` and must not store or log the rest. (2) Pin the exact version (`flutter_native_contact_picker: 0.0.11`, no caret) because the uploader is unverified; re-review the diff on upgrade. (3) After `flutter pub get`, verify the merged Android manifest has no `READ_CONTACTS` and `Info.plist` has no `NSContactsUsageDescription` (AC-S1, AC-S2).

### Scope

- Button «Kontaktlardan seç» in the «Müştəri» block of `AppointmentFormSheet` (create and edit; wherever `ClientPicker` shows the search field).
- Strict phone normaliser for contact numbers.
- Lookup of an existing client by phone; prefill of `NewClient` otherwise.
- New dependency `flutter_native_contact_picker: 0.0.11`; l10n AZ/RU/EN.

### Flow

1. Master opens «Yeni qeyd» → «Müştəri» shows the search field and, under it, a text button with a contacts icon «Kontaktlardan seç».
2. Tap → `selectPhoneNumber()` → system picker (iOS: list of contacts → contact card → tap a number; Android: list of phone entries).
3. Master cancels → picker closes, the form is unchanged.
4. Master picks «Leyla Məmmədova», `+994 (55) 111-22-33` → app gets `fullName`, `selectedPhoneNumber`.
5. App normalises the number → `551112233` → `GET /v1/clients?query=551112233`.
6. a. A result has `phoneNumber == "+994551112233"` → `ExistingClient` row «Leyla M. · +994 55 111-22-33» (the stored name of the existing client, not the contact name).
   b. No such result → `NewClient` card: name «Leyla Məmmədova», phone «55 111-22-33» (both editable).
7. «Saxla» → existing body (`clientId` or `client:{name, phoneNumber}`); backend links an existing client by phone in any case.

### Business Rules

1. **Button.** Text button «Kontaktlardan seç» (`appt_pick_contact`) with a contacts icon, min height 44, directly under the client search field, visible only in the search state (no client chosen). Hidden on web (not a target) — mobile only. Same for Free and Pro (D-45).
2. **Picker call.** Only `selectPhoneNumber()` (one person + one number). No `selectContact()`/`selectContacts()`, no multi-select, no import. While the picker is open the button is disabled (a second tap does nothing).
3. **Cancel.** `null` result → no change, no message.
4. **Picker failure.** `PlatformException` (for example Android `intent_error` when no contacts app exists) → error line `contacts_pick_error` (icon + text, live region) right under «Kontaktlardan seç», inside the form sheet; form unchanged. Not a snackbar: a snackbar is drawn under the open sheet (ACC-D1, `b2ac51e`). The line disappears at the next tap on the button and when the search text changes.
5. **Name.** `fullName` trimmed, inner whitespace collapsed to one space, cut to the first 60 characters (UI-26 name limit). `null`/empty → name field empty; the existing rule then asks for it on save (`err_appt_client`, name 2–60).
6. **Phone normalisation** `azPhoneFromContact(raw) → String? (9 digits)`:
   - Remove spaces, `-`, `(`, `)`, `.` and Unicode direction marks; keep digits and one leading `+`. Any other character (letters, `*`, `#`, `,`, `;`, `/`) → invalid.
   - Accept exactly these forms (`N` = 9 digits, first digit `1`–`9`): `+994N`, `00994N`, `994N`, `0N`, `N`.
   - Anything else (other country code, 7–8 or 10+ national digits, extension) → `null` (invalid). Never truncate.
7. **Valid phone → lookup.** `GET /v1/clients?query=<9 digits>` (existing `searchClients`). The first item with `phoneNumber == "+994" + N` → `ExistingClient` with that item (its stored `name` and `phoneNumber`). No such item → `NewClient(name, N)`.
8. **Lookup failure** (`err_network`, `5xx`, timeout) → `NewClient(name, N)` without a message. On save, backend find-or-create links the existing client by phone (CLIENT-01 rule 1), so no duplicate is created; the stored client name is kept.
9. **Invalid phone** → `NewClient(name, "")` and the hint `contacts_phone_not_az` under the phone field («Nömrə +994 formatında deyil — əl ilə yazın»). The hint disappears when the phone field is edited. The master can save without a phone (phone is optional, UI-26).
   The hint: replaced by [TECH-75](R1/TECH-75-client-phone-and-new-client.md) rule 39 (D-221) — the same field explanation `err_phone_not_az` as for a refused paste; the key `contacts_phone_not_az` is removed.
10. **After pick** the result behaves exactly like a manual choice: ✕ on `ExistingClient` clears it; the `NewClient` card fields are editable; «Mövcuddan seç» returns to search.
11. **Duplicates.** A pick never creates a client by itself. A client is created only on «Saxla», and only by the backend's find-or-create by `(business_id, phone_number)`. Two picks of the same contact for two appointments → one client.
12. **Existing client name wins.** When the phone matches an existing client, the contact's name is not sent and the client is not renamed (CLIENT-01 rule 1).
13. **Privacy.** The app reads only the picked name and the picked number. Other numbers of the contact (`phoneNumbers` on iOS) are ignored, not stored, not sent. Nothing from the picker is written to Hive, shared preferences, logs, analytics events or crash reports. No `READ_CONTACTS` / `NSContactsUsageDescription` / `permission_handler` call.
14. **Edit mode.** In «Qeydi redaktə et», the button is shown when the client is cleared (search state); the resulting `PATCH` is the existing one (`clientId` or `client`).
15. **Errors on save.** Unchanged (UI-26): `400 VALIDATION_ERROR` mapping, `err_network`, `409 APPOINTMENT_OVERLAP` flow.

### Assumptions

- **A1** Only Azerbaijani numbers are accepted (system rule: phones `+994`). A foreign number in a contact fills the name only (rule 9).
- **A2** On iOS the master must tap a **number** on the contact card (property picker). A contact without numbers cannot be picked; the master cancels. On Android the picker lists only entries with a number.
- **A3** Existing-client match uses the search endpoint (no new API). Its default page size is enough: 9 consecutive digits match at most one stored `+994` number per master.
- **A4** No "save to contacts" or sync back to the phone.
- **A5** The client screen («Müştərilər» → «Yeni müştəri», UI-27) does not get the button in FB-06.

### ⚠️ Discrepancies / Open Questions

- **Q-FB06-1 (for Nigar)** Also add «Kontaktlardan seç» to «Müştərilər» → new client (UI-27)? Recommendation: later, as a separate small task after Leyla's review of FB-06.
- **Q-FB06-2 (for Nigar → Tural, only if Leyla asks)** App Store privacy label / Google Data safety: the client name and phone were already declared as user-entered data; picking them from contacts does not add a new data type because the app does not access the contacts store. Leyla confirms.
- **Q-FB06-3 (tech, Ivan/Qabil)** Flutter upgrade to ≥ 3.44 in CI unlocks `0.0.13`; not required for FB-06.

### ✅ Acceptance Criteria

Format Given / When / Then. Picker results are faked through the plugin's platform interface (`FlutterNativeContactPickerPlatform.instance`), requests through the mocked `Dio` adapter.

**Validation / invalid input (normaliser, unit)**
- [ ] AC-V1 Given raw numbers `+994 55 111 22 33`, `+994(55)111-22-33`, `00994551112233`, `994551112233`, `055 111 22 33`, `551112233`, When normalised, Then each returns `551112233`.
- [ ] AC-V2 Given `+7 916 123 45 67`, `+90 532 123 45 67`, `55111223` (8 digits), `05511122334` (11 digits), `+9945511122334` (10 national digits), `+994 055 111 22 33`, When normalised, Then each returns `null` (never a truncated number).
- [ ] AC-V2b Given `012 345 67 89` (Baku landline), When normalised, Then `123456789`.
- [ ] AC-V3 Given `55 111 22 33 ext. 5`, `*100#`, `551112233;1`, empty string, When normalised, Then `null`.
- [ ] AC-V4 Given `fullName` = `"  Leyla   Məmmədova "`, Then the name field is «Leyla Məmmədova»; Given a 75-character name, Then the first 60 characters; Given `fullName` `null`, Then the name field is empty and «Saxla» shows `err_appt_client`.

**Core logic**
- [ ] AC-C1 Given no client chosen, Then «Kontaktlardan seç» is shown under the search field; Given `ExistingClient` or `NewClient` is shown, Then the button is not shown.
- [ ] AC-C2 Given the picker returns «Leyla Məmmədova» / `+994 55 111 22 33` and `GET /v1/clients?query=551112233` returns an item `{id: C1, name: "Leyla M.", phoneNumber: "+994551112233"}`, Then `ExistingClient` «Leyla M.» is shown; When «Saxla», Then the `POST /v1/appointments` body has `clientId: C1` and no `client`.
- [ ] AC-C3 Given the same pick and the search returns no item with `phoneNumber` `+994551112233` (for example only `+994551112230`), Then the `NewClient` card shows name «Leyla Məmmədova» and phone «55 111-22-33»; When «Saxla», Then the body has `client: {name: "Leyla Məmmədova", phoneNumber: "+994551112233"}`.
- [ ] AC-C4 Given the search request fails (network), Then the `NewClient` card is prefilled as in AC-C3 and no error is shown.
- [ ] AC-C5 (backend safety net, existing behaviour) Given client C1 with `+994551112233` exists, When `POST /v1/appointments` with `client: {name: "Leyla Məmmədova", phoneNumber: "+994551112233"}`, Then `201`, response `client.id = C1`, name stays «Leyla M.», the master still has exactly one client with that phone.
- [ ] AC-C6 Given the picker returns `+7 916 123 45 67`, Then the `NewClient` card has the contact name, an empty phone and the hint `contacts_phone_not_az`; no `GET /v1/clients` request; When the phone field is edited, Then the hint disappears.
- [ ] AC-C7 Given the picker returns `null` (cancel), Then the form is unchanged and no request is sent.
- [ ] AC-C8 Given `ExistingClient` from a pick, When ✕ is tapped, Then the search state with «Kontaktlardan seç» is shown again.
- [ ] AC-C9 Given the edit form of a scheduled appointment, When the client is cleared and a contact matching client C2 is picked, Then «Saxla» sends `PATCH` with `clientId: C2`.
- [ ] AC-C10 Given the button was tapped and the picker is open, When it is tapped again, Then `selectPhoneNumber` is called once.

**Error handling**
- [ ] AC-E1 Given the plugin throws `PlatformException(code: "intent_error")`, Then the error line `contacts_pick_error` is shown under «Kontaktlardan seç» inside the sheet, no snackbar is shown, and the form is unchanged; When the master types in the search field, Then the line disappears.
- [ ] AC-E2 Given a pick produced `NewClient` and save fails with `err_network`, Then the form stays open with the prefilled values (existing UI-26 behaviour).

**Security / privacy**
- [ ] AC-S1 Given a release Android build, Then the merged `AndroidManifest.xml` contains no `android.permission.READ_CONTACTS` and no `WRITE_CONTACTS`.
- [ ] AC-S2 Given the iOS project, Then `Info.plist` has no `NSContactsUsageDescription` and no code calls `CNContactStore.requestAccess` or `permission_handler` for contacts; the pick works on a device where Contacts access for Sheasy was never granted.
- [ ] AC-S3 Given iOS returns 3 numbers in `phoneNumbers` and one `selectedPhoneNumber`, Then only `selectedPhoneNumber` is used; the other numbers are not in any request, log line, Hive box or analytics event.
- [ ] AC-S4 Given any pick, Then no log line (debug or release) contains the contact name or number; `domain_events` are unchanged (no new event).
- [ ] AC-S5 `pubspec.yaml` has `flutter_native_contact_picker: 0.0.11` (exact, no `^`); `pubspec.lock` resolves to `0.0.11`.

**API contract**
- [ ] AC-A1 Request bodies are the existing `CreateAppointmentRequest` / `UpdateAppointmentRequest`; `GET /v1/clients` uses the existing `query` parameter; no OpenAPI change.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| GET | `/v1/clients?query=` (existing, lookup by 9 digits) | Yes |
| POST | `/v1/appointments` (unchanged) | Yes |
| PATCH | `/v1/appointments/{appointmentId}` (unchanged) | Yes |

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `appt_pick_contact` | Kontaktlardan seç | Выбрать из контактов | Choose from contacts |
| `contacts_phone_not_az` | Nömrə +994 formatında deyil — əl ilə yazın | Номер не в формате +994 — введите вручную | The number is not a +994 number — type it in |
| `contacts_pick_error` | Kontaktları açmaq olmadı | Не удалось открыть контакты | Couldn't open contacts |
| `a11y_pick_contact` | Telefonun kontaktlarından müştəri seçin | Выбрать клиента из контактов телефона | Choose a client from phone contacts |

### Implementation notes (non-binding)

- `profile_format.dart`: `String? azPhoneFromContact(String raw)` (pure, unit-tested). Do not change `phoneDigits()` (used while typing).
- `client_picker.dart`: `_pickContact()` → plugin → normalise → `searchClients(N)` → `widget.onChanged(ExistingClient | NewClient)`; set `_name`/`_phone` controllers for `NewClient`; local `bool _picking` and `bool _phoneHint`.
- Wrap the plugin in a tiny provider (`contactPickerProvider`) so widget tests override it instead of the platform channel.
- iOS: no `Info.plist` change. Android: no manifest change.

### Tests

Unit (`apps/mobile/test/features/onboarding/profile_format_test.dart` or new `contact_phone_test.dart`): AC-V1…V3 table.

Widget (`apps/mobile/test/features/appointment_form/appointment_form_test.dart`): AC-V4, C1…C4, C6…C10, E1, E2, S3 (fake picker returns 3 numbers; assert request bodies).

Golden (light + dark): search state with the «Kontaktlardan seç» button; `NewClient` card with `contacts_phone_not_az`.

Build checks (Idrak / CI): AC-S1 — `./gradlew :app:processReleaseManifest` and grep the merged manifest; AC-S2 — grep `ios/Runner/Info.plist`; AC-S5 — grep `pubspec.yaml`/`pubspec.lock`.

Manual (Idrak → Tural, real devices iOS + Android): no permission dialog appears; pick a contact with 2 numbers (iOS: choose the second) → that number is filled; pick a client that already exists → existing client row; pick a foreign number → name only + hint; save twice with the same contact → one client in «Müştərilər».

### Definition of Done

`flutter analyze` clean; unit + widget + golden tests green (light + dark, AZ/RU/EN); no hard-coded strings; Leyla's review done (library, permissions, privacy); manual check on one iOS and one Android device.

### 📎 Dependencies

- UI-26 (appointment form), CLIENT-01 (find-or-create by phone, search by digits), APPT-01 — done.
- D-105 (system picker only).
- Leyla: review of the new dependency and AC-S1…S5.

### 🚫 Out of Scope

- Reading or importing the address book; permission prompts; syncing contacts.
- «Kontaktlardan seç» on the clients screen (Q-FB06-1), onboarding or online booking.
- Foreign numbers (system is `+994` only).
- Saving Sheasy clients back to phone contacts.
- Upgrade of Flutter / plugin to 0.0.13 (Q-FB06-3).
- FB-04 (schedule), FB-05 (custom service autosave).
