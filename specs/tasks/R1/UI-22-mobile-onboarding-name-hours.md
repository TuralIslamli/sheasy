## 🎫 TASK: [UI-22] Mobile: onboarding steps «Adınız» and «İş saatları» (D-20)

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** · Backlog: MOB-05 · Updated 2026-11-29 (D-43 API shape, D-48 legal line)

### Context
D-20: after password and sector, two skippable steps — name and working hours. Name is needed for the public page; hours are needed for online booking.

### Figma reference
Not drawn. HTML prototype by Aleksandra `docs/design/prototypes/onboarding/` + `specs/screens/A-onboarding.md` (to be created). node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Sector (existing): «Keç» / «Saxla və davam et» → `PATCH /v1/me/profile {sectors}` (skip sends nothing).
- Name: input «Adınız» (2–60, letters/space/`-'.`), «Keç», «Davam et»; loading; error.
- Working hours: weekday chips (Mon–Sun, default Mon–Sat selected), start/end pickers on 15-min grid (default 10:00–19:00), «Keç», «Saxla»; validation error «Başlama vaxtı bitmə vaxtından əvvəl olmalıdır».
- Welcome: «Xoş gəlmisiniz, {firstName}!» or «Xoş gəlmisiniz!» if no name → `PATCH {onboardingCompleted:true}` → Home.
- Light/dark.

### Components
`OnboardingNameStep`, `WorkHoursPicker` (reused in UI-24), existing `StepIndicator` (5 steps after OTP: password, sector, name, hours, welcome — Aleksandra confirms).

### Business rules
1. Order: Password → Sector → Name → Working hours → Welcome.
2. Skip saves nothing for that step.
3. Hours step sends `PUT /v1/me/working-hours` with each selected weekday as `{weekday, isWorking:true, start, end, breaks:[]}`; unselected weekdays are omitted (= non-working). Breaks and days off are set later in Settings → «İş qrafiki» (UI-24, UI-31).
4. If the app is killed before Welcome, next start resumes at Sector (`onboardingCompletedAt == null`).
5. Greeting uses first word of `displayName`.

### Data
`PATCH /v1/me/profile`, `PUT /v1/me/working-hours`. Mock: `USE_MOCKS=true` returns `MeResponse` fixtures.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `onb_name_title` | Adınız | Ваше имя | Your name |
| `onb_name_hint` | Müştərilər sizi bu adla görəcək | Клиенты увидят вас под этим именем | Clients will see you by this name |
| `onb_hours_title` | İş saatları | Рабочие часы | Working hours |
| `onb_hours_hint` | Müştərilər yalnız bu saatlarda online qeyd edə biləcək | Клиенты смогут записаться онлайн только в эти часы | Clients can book online only during these hours |
| `skip` | Keç | Пропустить | Skip |
| `err_hours_order` | Başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало должно быть раньше окончания | Start must be before end |
| `welcome_no_name` | Xoş gəlmisiniz! | Добро пожаловать! | Welcome! |

### ✅ Acceptance Criteria
- [ ] Steps appear in the order of rule 1; each of Sector/Name/Hours has «Keç».
- [ ] When the name is skipped, then Welcome shows «Xoş gəlmisiniz!» and Home greets without a name.
- [ ] When hours Mon–Fri 09:00–18:00 are saved, then `PUT` body has 5 days, each `{isWorking:true, start:"09:00", end:"18:00", breaks:[]}`.
- [ ] When start ≥ end, then «Saxla» is disabled and `err_hours_order` is shown.
- [ ] When the app restarts mid-onboarding, then it resumes at Sector.
- [ ] Welcome sends `onboardingCompleted: true` exactly once.

### Definition of Done
analyze clean; widget tests per state; golden for `WorkHoursPicker` light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Breaks and days off in onboarding (Settings, UI-24 / UI-31); avatar.
