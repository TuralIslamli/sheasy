## 🎫 TASK: [UI-22] Mobile: onboarding steps «Adınız» and «İş saatları» (D-20)

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** · Backlog: MOB-05 · Updated 2026-11-29 (D-43 API shape, D-56 sign-in without password + contact phone), 2026-12-22 (DOC-03: 3 dots by D-91, keys of A-onboarding §7, phone errors), 2026-12-23 (DOC-04: common break 13:00–14:00 by default, D-147)

### Context
D-20: after the account is created (email code, Google or Apple — D-56) and the sector step, two skippable steps — name with contact phone, and working hours. Name and phone are needed for the public page (the client calls the master, D-44); hours are needed for online booking.

### Figma reference
Not drawn. HTML prototype by Aleksandra `docs/design/prototypes/mobile-r1/` + `specs/screens/A-onboarding.md` (source of layout, states and texts). node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Sector (existing): «Keç» / «Saxla və davam et» → `PATCH /v1/me/profile {sectors}` (skip sends nothing).
- Name: input «Adınız» (2–60, letters/space/`-'.`), pre-filled with the Google / Apple name when UI-21 passes one; input `onb_phone_label` (`+994` prefix fixed, mask `XX XXX-XX-XX`, optional) with hint `onb_phone_hint`; «Keç», «Davam et» → `PATCH /v1/me/profile {displayName, contactPhone}` (only non-empty fields are sent); loading; error (`400 VALIDATION_ERROR` on a field → message under it).
- Working hours: weekday chips (Mon–Sun, default Mon–Sat selected), start/end pickers on 15-min grid (default 10:00–19:00), «Keç», «Saxla»; validation error «Başlama vaxtı bitmə vaxtından əvvəl olmalıdır».
- Welcome: «Xoş gəlmisiniz, {firstName}!» or «Xoş gəlmisiniz!» if no name → `PATCH {onboardingCompleted:true}` → Home.
- Light/dark.

### Components
`OnboardingNameStep`, `WorkHoursPicker` (reused in UI-24), existing `StepIndicator`: **3 dots** — Sector → Name → Hours — for every sign-in method (email code, Google, Apple; D-91); email and code screens are not onboarding steps and have no dots; Welcome has no dots. Screen reader: `a11y_step` «Addım {n} / {total}» with `total = 3`.

### Business rules
1. Order: (account created by UI-21) → Sector → Name + phone → Working hours → Welcome.
2. Skip saves nothing for that step.
3. Hours step sends `PUT /v1/me/working-hours` with each selected weekday as `{weekday, isWorking:true, start, end, breaks:[{start:"13:00", end:"14:00"}]}`: the common break «Ümumi fasilə» is on by default with 13:00–14:00, the master may change its times or switch it off, then `breaks:[]` (D-147, FB-12; rules and errors: `specs/tasks/FB-12-onboarding-common-break.md`). Unselected weekdays are omitted (= non-working). Breaks for single days and days off are set later in Settings → «İş qrafiki» (UI-24, UI-31).
4. If the app is killed before Welcome, next start resumes at Sector (`onboardingCompletedAt == null`).
5. Greeting uses first word of `displayName`.
6. Phone is validated locally as `+994` + 9 digits; any operator code is accepted (landline allowed); no SMS verification (D-56). Fewer than 9 digits → «Davam et» disabled and `err_phone_incomplete`; a `400 VALIDATION_ERROR` on `contactPhone` from the server → `err_phone_invalid`. `err_phone_not_allowed` is **never** used here: it is only for a client phone of an online booking (release-1 §9 key notes).

### Data
`PATCH /v1/me/profile`, `PUT /v1/me/working-hours`. Mock: `USE_MOCKS=true` returns `MeResponse` fixtures.

### Localization
All keys and texts of these screens: `specs/screens/A-onboarding.md` §7, also listed in release-1 §9 (incl. `a11y_step`, `onb_sector_*`, `onb_name_sub`, `onb_name_label`, `onb_name_placeholder`, `err_name_invalid`, `err_phone_incomplete`, `err_phone_invalid`, `onb_continue`, `onb_days_label`, `onb_hours_label`, `onb_hours_start`, `onb_hours_end`, `err_no_days`, `onb_hours_later`, `onb_hours_save`, `welcome_named`, `welcome_body`, `welcome_cta`, `weekday_full_names`). Keys to drop from `.arb`: `reg_title_step4`, `reg_subtitle_step4`, `reg_subtitle_step4_badge`, `complete_registration_btn`, `skip_btn`. Main keys:

| Key | AZ | RU | EN |
|---|---|---|---|
| `onb_name_title` | Adınız | Ваше имя | Your name |
| `onb_name_hint` | Müştərilər sizi bu adla görəcək | Клиенты увидят вас под этим именем | Clients will see you by this name |
| `onb_hours_title` | İş saatları | Рабочие часы | Working hours |
| `onb_hours_hint` | Müştərilər yalnız bu saatlarda online qeyd edə biləcək | Клиенты смогут записаться онлайн только в эти часы | Clients can book online only during these hours |
| `skip` | Keç | Пропустить | Skip |
| `err_hours_order` | Başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало должно быть раньше окончания | Start must be before end |
| `welcome_no_name` | Xoş gəlmisiniz! | Добро пожаловать! | Welcome! |
| `onb_phone_label` | Telefon nömrəniz | Ваш номер телефона | Your phone number |
| `onb_phone_hint` | Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək | Клиенты будут звонить на этот номер после записи | Clients will call this number after booking |

### ✅ Acceptance Criteria
- [ ] Steps appear in the order of rule 1; each of Sector/Name/Hours has «Keç».
- [ ] When the name is skipped, then Welcome shows «Xoş gəlmisiniz!» and Home greets without a name.
- [ ] When name «Aynur» and phone `50 123 45 67` are entered, then `PATCH /v1/me/profile` has `{displayName:"Aynur", contactPhone:"+994501234567"}`; when only the name is entered, the body has no `contactPhone`.
- [ ] When the master came from Google with the name «Aynur Məmmədova», then «Adınız» is pre-filled with it and nothing is sent until «Davam et».
- [ ] When `50 123 45` (8 digits) is entered, then «Davam et» is disabled and `err_phone_incomplete` is shown; when the server answers `400 VALIDATION_ERROR` on `contactPhone`, then `err_phone_invalid` is shown under the field; `err_phone_not_allowed` never appears on this screen.
- [ ] For an email-code sign-in and for a Google / Apple sign-in, the step indicator shows 3 dots (Sector = 1, Name = 2, Hours = 3); Welcome shows none.
- [ ] When hours Mon–Fri 09:00–18:00 are saved with the default common break, then `PUT` body has 5 days, each `{isWorking:true, start:"09:00", end:"18:00", breaks:[{start:"13:00", end:"14:00"}]}` (D-147).
- [ ] When the common break is switched off and hours Mon–Fri 09:00–18:00 are saved, then each of the 5 days has `breaks:[]`.
- [ ] When start ≥ end, then «Saxla» is disabled and `err_hours_order` is shown.
- [ ] When the app restarts mid-onboarding, then it resumes at Sector.
- [ ] Welcome sends `onboardingCompleted: true` exactly once.

### Definition of Done
analyze clean; widget tests per state; golden for `WorkHoursPicker` light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Breaks for single days and days off in onboarding (Settings, UI-24 / UI-31); avatar. The common break is in scope since D-147 (FB-12).
