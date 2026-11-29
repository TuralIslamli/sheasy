# A5 / A6 / Welcome — Onboarding «Adınız», «İş saatları», Welcome

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-22 (MOB-05) · Decisions: D-20, D-19, D-26
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=onbname|onbhours|welcome`.** Not in Figma. UI-22 mentions `prototypes/onboarding/`; by Nigar's request all mobile R1 screens are in `prototypes/mobile-r1/`.

Shell = the auth shell (A2): brand gradient header with back, 6 dots (name = 5, hours = 6), icon plate, title `titleXl`; subtitle under the header (`bodyMd`, secondary); bottom bar: primary + ghost «Keç» (secondary text, 44).

## «Adınız»

Field «Ad və soyad», placeholder «Məs.: Aynur Məmmədova», help «Online qeyd səhifənizdə və salamlamada göstərilir». States: empty (CTA disabled) · filled · error · saving. Skip saves nothing.

## «İş saatları» — `WorkHoursPicker` (reused in M-schedule)

«İş günləri»: 7 toggle chips 44 × 44 «Be Ça Çə Ca Cü Şə Ba» (default Be–Şə on; `aria-pressed`, label = full weekday). «Saatlar»: pair Başlama / Bitmə (default 10:00 – 19:00), tap → wheel (15 min). Info banner: breaks and days off are set later in Ayarlar → İş qrafiki. States: default · wheel open · start ≥ end (`err_hours_order`, «Saxla» disabled) · no day selected (new error, disabled) · saving.

## Welcome

Gradient tile 88 with sparkles, «Xoş gəlmisiniz, {firstName}!» / `welcome_no_name`, body, CTA «Başlayaq» → `PATCH {onboardingCompleted:true}` → Home. The confetti from the current code may stay. With reduced motion it must not play.

## New texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `onb_name_label` | Ad və soyad | Имя и фамилия | Full name |
| `onb_name_placeholder` | Məs.: Aynur Məmmədova | Напр.: Айнур Мамедова | E.g.: Aynur Mammadova |
| `onb_name_help` | Online qeyd səhifənizdə və salamlamada göstərilir | Показывается на странице онлайн-записи и в приветствии | Shown on your booking page and in the greeting |
| `err_name_invalid` | Ad 2–60 hərfdən ibarət olmalıdır | Имя: от 2 до 60 букв | Name must be 2–60 letters |
| `onb_days_label` / `onb_hours_label` | İş günləri / Saatlar | Рабочие дни / Часы | Working days / Hours |
| `err_no_days` | Ən azı 1 iş günü seçin | Выберите хотя бы 1 рабочий день | Choose at least 1 working day |
| `onb_hours_later` | Fasilələri və istirahət günlərini sonra Ayarlar → İş qrafiki bölməsində əlavə edə bilərsiniz. | Перерывы и выходные можно добавить позже: Настройки → График работы. | You can add breaks and days off later in Settings → Work schedule. |
| `welcome_named` | Xoş gəlmisiniz, {firstName}! | Добро пожаловать, {firstName}! | Welcome, {firstName}! |
| `welcome_body` | Hesabınız hazırdır. Xidmətlərinizi əlavə edin və online qeyd linkinizi müştərilərlə paylaşın. | Аккаунт готов. Добавьте услуги и поделитесь ссылкой онлайн-записи с клиентами. | Your account is ready. Add your services and share your booking link with clients. |
| `welcome_cta` | Başlayaq | Начнём | Let's start |

Assumption: with no day selected, «Saxla» is disabled (UI-22 does not say). The master can still «Keç».
