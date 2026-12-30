# Release 1 (R1) — Specification

Status: draft for review · Author: Sergei (System & Business Analyst) · Created 2026-11-28 · Updated 2026-11-29 (D-56…D-60; security review of passwordless sign-in F-01…F-14, `docs/security/R1-auth-passwordless-review.md`, accepted by Nigar) · Updated 2026-12-22 (§6.4 rule 5a D-83 and rule 8 as built; §6.5 rule 1, §6.11 rules 4 and 9, §6.13 rule 1 — person-name rule D-123; §6.9.2–§6.9.3 days-off PATCH and conflicts range; §6.15 rule 4 as built; §6.20 rule 4 and diagram — D-84; §9 keys of A2-sign-in, A-onboarding, `weekday_full_names`, key notes) · Updated 2026-12-23 (DOC-04, decisions D-136…D-184: special hours on a date §3, §6.9, §6.12; onboarding break §4 US-M-02, §6.9.1 rule 6; price of a completed appointment §6.10 rule 7; client-name rule 9b after TECH-64; master address §3.1; public page without cache §6.6 rule 10, §7 E12, §8 rule 2, diagram §5.2) · Updated 2026-12-23 (batch 5, TECH-69: §6.20 rule 8 and §9 `email_change_maybe_done`, TECH-68) · Updated 2026-12-23 (CLIENT-02: §6.11 rule 10, API 0.9.2)
Backlog: `docs/product/backlog.md` → R1-01 · Product vision: `docs/product/vision.md`
Decisions applied: D-20, D-25, D-28…D-35, D-41, D-43 (schedule), D-44 (client never cancels), D-45 (no commercial limits), D-46 (immediate deletion), D-47 (domain `sheasy.az`), D-48 (security review R1-02), **D-56 (sign-in by email code, Google, Apple; no SMS, no password), D-57 + D-60 («Zəng et» / «Mesaj» → WhatsApp with a reminder text), D-58 (no closed beta, iOS + Android at once), D-59 (business workspace, entitlements, events)** — `docs/product/decisions.md`. D-22 (password rules) and D-03 (SMS OTP 5 min) no longer apply (replaced by D-56). Security requirements: `docs/SECURITY.md`, reviews `docs/security/R1-spec-review.md` and `docs/security/R1-auth-passwordless-review.md`.

Related contracts (must stay consistent with this document):

- API: `specs/api.openapi.yaml` (version 0.9.2)
- Data model: `specs/data-models.md`
- Push: `specs/push-matrix.md`
- Tasks: `specs/tasks/R1/README.md`

Domains (D-47): `{WEB_DOMAIN}` = public web host, default **`sheasy.az`** (booking page `https://sheasy.az/<slug>`); `{API_DOMAIN}` = API host, default **`api.sheasy.az`** (base `https://api.sheasy.az/v1`). Both stay configuration (`WEB_DOMAIN`, `API_DOMAIN` env vars in backend and web), never hard-coded; staging/dev hosts are set by Qabil in R1-06 (e.g. `stg.sheasy.az`, `api-stg.sheasy.az`). `sheasy.com`, `www.sheasy.com` and `www.sheasy.az` answer `308` to `https://sheasy.az` with path and query preserved; there is no `api.sheasy.com`. `sheasy.app` is not used (D-38). Sign-in emails are sent from `no-reply@sheasy.az` (`EMAIL_FROM`).

Legend: `⚠️ Assumption (needs confirmation)` — chosen by the analyst, work continues on it, listed in `docs/product/open-questions.md` (Q-57…Q-59, Q-67, Q-69…Q-73) with the person who must confirm it (Tural / Leyla / Nigar).

---

## 1. Goal

Put Sheasy in the hands of the first **100 masters** (D-28) with a product that is useful on day one:

1. The master runs their own appointment book on the phone (services, prices, work schedule, calendar, clients).
2. The master shares one public link `{WEB_DOMAIN}/<slug>`; clients book themselves through it without any app or account, and the booking is confirmed automatically (D-29, D-31, D-33).
3. The master learns about each new online booking by push (D-32).

Success signal for R1 (product, not a release gate): a master registers, sets up at least one service and working hours, shares the link, and receives at least one online booking.

## 2. Tier model in R1

R1 ships **Free only** (D-25) and **Free has no commercial limits** (D-45): services, appointments and clients are unlimited. Paid features will later be **additional services** on top of Free, once there is a user base (D-45). There is no paywall and no subscription check anywhere in R1.

Technical anti-abuse limits (sign-in codes, public booking L1–L7, rate limits) are protection, not tariff limits; they apply equally to everyone and stay (D-45, D-48).

| Capability | Free (R1) | Paid add-ons (later, D-45) |
|---|---|---|
| Sign-in / sign-up by email code, Google, Apple (iOS) | Yes | — |
| Services with prices | Yes, unlimited | — |
| Work schedule: weekly hours, breaks, days off (D-43) | Yes | — |
| Calendar (create / edit / cancel / statuses) | Yes, unlimited | — |
| «Zəng et» and «Mesaj» (WhatsApp with a ready reminder text, sent by the master) (D-57, D-60) | Yes | — |
| Public booking link + online booking (auto-confirmed) | Yes (D-29) | — |
| Clients list (auto from appointments) | Yes, unlimited | — |
| Push to master about a new online booking | Yes (D-32) | — |
| Income for a day, a week, a month and chosen dates: sum and number of completed appointments (D-381) | Yes | — |
| Voice (STT), automated client reminders (WhatsApp Business, D-61 pending), SMS to client, analytics (chart, top services, average price), expenses, campaigns, salon seats, payments | No | deferred (D-25, D-30, D-61, `vision.md`) — not specified in R1 |

Paid features will be switched on per business through **entitlements** (`business_entitlements`, §6.18), not through checks of a tier in code. The table exists in R1 and is empty; `businesses.subscription_tier = 'free'` is stored for information only. No endpoint in R1 reads either for gating.

## 3. Scope

### 3.1 In scope

| Area | What |
|---|---|
| Auth (D-56) | One flow for sign-in and sign-up: 6-digit code to email, Google Sign-In (iOS, Android), Sign in with Apple (iOS); automatic linking by verified email for trusted addresses (§6.3 rule 5); acceptance of Terms and Privacy Policy on the sign-in screen; 30-day sliding session; logout; log out on all devices; change of email confirmed by both addresses; no password, no SMS |
| Onboarding (D-20) | After the account is created: sector (multi-select, skippable) → name «Adınız» + contact phone (skippable) → working hours «İş saatları» (skippable) → welcome |
| Profile | Display name, contact phone (not verified, shown to clients, D-56), address (optional; by default shown only on the confirmation after an online booking, the master may show it on the booking page; FB-11, D-137, D-138), sectors, language, public slug, online booking on/off, buffer between online bookings, account deletion (confirmed by an email code) |
| Services | Create / edit / deactivate / delete; name, duration, price in AZN; no count limit (D-45) |
| Work schedule (D-43) | Weekly working hours per weekday; 0–3 breaks per working day; special hours on one date — own working period and 0–3 breaks that replace the weekly hours of that date, shorter or longer (FB-10, D-136, D-152); days off by date (single date or date range, e.g. vacation); list of existing appointments that fall outside the schedule (never auto-cancelled) |
| Calendar | Master creates, edits, cancels appointments, changes status (scheduled / completed / cancelled / no_show); week and month view (existing UI); days off marked; «Zəng et» and «Mesaj» (WhatsApp with a reminder text) on cards and in the detail (D-57, D-60) |
| Architecture (D-59) | Business workspace + memberships (owner only), entitlements table (empty), domain events — schema and service layer only; the API stays one-master |
| Public booking | Web page `{WEB_DOMAIN}/<slug>`: master name, services, free slots, form (name + phone, no OTP), one consent line with a link to the Privacy Policy under the button and no checkbox (D-382, FB-21), auto-confirmation, confirmation screen with the master's phone and, if set, the master's address with a map link (FB-11) |
| Clients | Auto-created from appointments (dedup by phone); list with search; detail with history; edit name / phone / notes; delete a client, whose appointments and amounts stay (D-219, §6.11 rule 10) |
| Income | Sum and number of completed appointments for a day, a week, a month or chosen dates (up to 366 days): card «Gəlir · bu ay» on Home and the screen «Gəlir» (D-381, §6.10a) |
| Push | FCM push to all master devices on a new online booking; Android lock screen shows content only after unlock (D-48) |

### 3.2 Out of scope (R1)

- Analytics (chart, top services, average price, comparison of periods), expenses and profit, the finance screen, export of amounts (release 2, D-30, D-36). What R1 has about income is only the «Income» row of §3.1 (D-381, FB-17). The Home weekly income card and the bell of the original design stay hidden in R1 (D-41); the R1 card «Gəlir · bu ay» is a different one.
- Pro / paid add-ons, paywall, subscriptions, payments, acquiring (D-25, D-45).
- Voice / STT, SHEASY long-press voice widget behaviour beyond the existing Free stub.
- SMS, email or push to clients; automated client reminders of any kind, incl. WhatsApp Business Platform (D-32, D-61 pending). The master sends WhatsApp messages himself (D-57, D-60).
- Client self-cancel / reschedule of any kind — the client calls the master (D-44).
- Special hours on several dates at once, repeating special days, «copy to other dates», working past midnight (FB-10 Out of Scope). Special hours on one date are in scope since D-136 (§6.9).
- Automatic cancellation or moving of appointments when the schedule changes (D-43: conflicts are shown, the master decides).
- Showing the reason for unavailable dates on the public page (vacation, day off) — dates are simply disabled.
- Manual client creation without an appointment; client merge.
- Profile photo / avatar upload (initials only).
- Passwords of any kind; SMS codes; phone verification; unlinking Google / Apple; merging two accounts; Apple server-to-server notifications (D-56).
- Re-acceptance of updated Terms / Privacy Policy by existing masters (versions are stored; the re-accept flow comes with the first change of the documents).
- Notification centre / bell list (D-41).
- Salon level (admin / staff members, seats, invitations), marketplace / master discovery, SEO landing, blog, pricing pages (web release is the booking page + legal pages). The data model is ready for the salon level (D-59).
- Analytics on `domain_events` (events are only collected).
- Service names in several languages; service ordering.

## 4. User stories and acceptance criteria

IDs: `US-M-NN` — master, `US-C-NN` — client. Each AC is binary. Detailed endpoint-level AC are in task files under `specs/tasks/R1/`.

### US-M-01 Sign in or sign up (D-56)

As a master, I want to get into Sheasy with my email, Google or Apple account, without a password, so that I start in seconds and cannot lose access because I forgot a password.

- [ ] The sign-in screen shows, on iOS: «Apple ilə davam et», «Google ilə davam et», «E-poçt ilə davam et»; on Android: «Google ilə davam et», «E-poçt ilə davam et» (no Apple button); under the buttons the line «Davam etməklə İstifadə şərtləri və Məxfilik siyasəti ilə razılaşırsınız» with both documents as links.
- [ ] There is one flow for new and returning masters: no separate «Qeydiyyat» / «Daxil ol» choice and no password field anywhere.
- [ ] Given I enter a valid email and tap «Kodu göndər», then a 6-digit code is sent to that email and the code screen opens with «{email} ünvanına göndərilən 6 rəqəmli kodu daxil edin», a 60 s resend countdown and the hint «Məktub gəlmədi? «Spam» qovluğunu yoxlayın».
- [ ] The answer to «Kodu göndər» is the same whether the email already has an account or not.
- [ ] Given a correct code within 10 minutes, when 6 digits are entered, then: if the email has an account, Home opens (or onboarding, if it was not finished); if not, the account is created with the accepted Terms and Privacy Policy versions and time, and onboarding opens.
- [ ] Given 3 wrong codes, then the code is invalidated, the input is locked for 10 minutes, and «Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin» is shown.
- [ ] Given I tap «Google ilə davam et» and choose an account whose email is verified, then I am signed in: into the account linked to this Google account, else into the account with the same email if that email is a Gmail or Google Workspace address (Google is linked to it), else a new account is created and onboarding opens.
- [ ] Given a Sheasy account exists with my email and the email is not a trusted address for automatic linking (e.g. `@mail.ru`, `@salon.az` without Google Workspace), when I tap «Google ilə davam et» or «Apple ilə davam et», then I see «Bu e-poçtla hesab artıq var. E-poçt ilə daxil olun» and the Email screen opens with my address pre-filled; no second account is created.
- [ ] Given I tap «Apple ilə davam et» on iOS, then the same rules apply; if I choose «Hide My Email», my account email is the Apple relay address and Settings shows it with the note «Apple-ın gizli ünvanı».
- [ ] Given I signed up by email with a Gmail address and later tap «Google ilə davam et» with that Google account, then I land in the same account with the same data (no duplicate account).
- [ ] Given I cancel the Google or Apple sheet, then I stay on the sign-in screen without an error.

### US-M-02 Onboarding (D-20, D-56)

As a new master, I want a short optional setup, so that the app and my booking page are ready quickly.

- [ ] After the account is created (any sign-in method), the steps are shown in this order: Sector → Name and phone «Adınız» → Working hours «İş saatları» → Welcome.
- [ ] Each of the three steps has «Keç» (skip); skipping saves nothing for that step.
- [ ] The Name step has two fields: «Adınız» and «Telefon nömrəniz» (`+994`, optional) with the hint «Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək»; the phone is not verified by SMS.
- [ ] Given I signed in with Google or Apple and the provider gave a name, then «Adınız» is pre-filled with it (not saved until I tap «Davam et»).
- [ ] Given I entered a name, then the welcome screen and Home greet me by the first word of the name; given I skipped it, then Home greets without a name («Sabahınız xeyir!»).
- [ ] Given I set working hours, then they are saved as my weekly schedule with the common break «Ümumi fasilə» 13:00–14:00 on every chosen working day; the break is on by default, and I can change its times or switch it off before saving (D-147, FB-12). Other breaks and days off are set later in Settings.
- [ ] Given I close the app during onboarding, when I open it again, then onboarding resumes from the Sector step; after Welcome it never shows again.

### US-M-03 Stay signed in / log out / change email (D-56)

- [ ] Given I signed in once, then I stay signed in on this phone while I open the app at least once every 30 days; I never type a password.
- [ ] Given I have not opened the app for more than 30 days, then the sign-in screen opens with my email pre-filled for «E-poçt ilə davam et».
- [ ] Given I tap «Çıxış» and confirm, then the session is revoked on the server, the device stops receiving push, local cached appointments and clients are deleted, and the sign-in screen opens.
- [ ] Given I tap «Bütün cihazlardan çıx» and confirm, then every session of my account on every phone is revoked, no phone receives push any more, local data on this phone is deleted, and the sign-in screen opens; the other phones open the sign-in screen at their next request.
- [ ] Settings → «E-poçt» shows my email and the linked methods (Google, Apple); I can change the email: enter a new address → code to my **current** address → after the correct code, a code to the new address → after the correct code the new email is shown, I stay signed in on this phone, all my other phones are signed out, and a notice is sent to the old address.
- [ ] Given I have no access to my current email, then the change screen shows «Köhnə e-poçta girişiniz yoxdur? Dəstək xidmətinə yazın» with the support address; the email cannot be changed in the app without the current address.
- [ ] Given the new email already belongs to another Sheasy account, then I see «Bu e-poçt başqa hesabda istifadə olunur» and no code is sent.

### US-M-04 Manage services

- [ ] I can add a service with name (1–60 chars), duration (15–480 min, step 5) and price (0–10 000 AZN, up to 2 decimals).
- [ ] There is no limit on the number of services (D-45).
- [ ] Two non-deleted services cannot have the same name (case-insensitive) — message «Bu adda xidmət artıq var».
- [ ] I can edit a service; existing appointments keep their original name, duration, and price.
- [ ] I can deactivate a service: it disappears from my booking page and from the create-appointment picker, but stays in my list as inactive.
- [ ] I can delete a service; it disappears everywhere except in past and future appointments that already use it.

### US-M-05 Set weekly working hours with breaks (D-43)

- [ ] For each weekday I can mark «İstirahət» (non-working) or set working hours start–end on a 15-minute grid.
- [ ] For each working day I can add 0–3 breaks («Fasilə»), each inside the working hours, not overlapping each other.
- [ ] Start must be earlier than end, for working hours and for each break.
- [ ] Online slots never start inside a break, and a service never overlaps a break.
- [ ] Changing working hours does not change or cancel existing appointments; after saving, if existing future appointments fall outside the new schedule, I see their list (US-M-05b, conflicts).

### US-M-05b Set days off and vacations (D-43)

- [ ] I can add a day off for one date or for a date range (e.g. vacation 20.12–05.01), with an optional description visible only to me.
- [ ] I can edit and delete upcoming and ongoing days off; past days off are not shown.
- [ ] Two of my days-off ranges cannot overlap — message «Bu tarixlər artıq istirahət günlərinə daxildir».
- [ ] On days off the public page shows no free times (the date is disabled, no reason shown to the client).
- [ ] Given I already have scheduled appointments on the dates I make a day off, then the day off is saved, the appointments are **not** cancelled, and I see «{count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın» with the list (date, time, client, service, «Zəng et»); tapping an item opens the appointment, where I can move or cancel it.
- [ ] The Work schedule screen shows «{count} qeyd qrafikdən kənardadır» while such appointments exist in the future.
- [ ] Days off are marked «İstirahət» in my calendar.

### US-M-06 Manage appointments in the calendar

- [ ] From SHEASY (tap) I can create an appointment: client (existing or new: name + optional phone), service (from list or custom name), date, start time, duration, price, notes.
- [ ] Given the new appointment overlaps a non-cancelled appointment, then I see «Bu vaxtda artıq qeyd var. Yenə də saxlansın?» and can save anyway or go back.
- [ ] I can create a manual appointment outside working hours, inside a break, or on a day off without a warning (the master decides).
- [ ] Appointments created online show a badge «Online».
- [ ] I can edit date, time, duration, service, price, client, notes of a scheduled appointment.
- [ ] I can mark a past or current appointment «Tamamlandı» or «Gəlmədi», and return it to «Gözlənilir».
- [ ] I can cancel a scheduled appointment; cancelled appointments are terminal and free the time for online booking immediately.
- [ ] Given I cancel an online appointment, then I see «Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir» with a «Zəng et» button (tel: link).

### US-M-07 Clients

- [ ] Each appointment with a phone number links to exactly one client per master (matched by phone); without a phone a new client is created by name.
- [ ] The Clients list shows name, phone, number of completed visits, last visit date; sorted by last activity, newest first.
- [ ] Search by any part of the name (case-insensitive) or by digits of the phone returns matching clients.
- [ ] Client detail shows all appointments of the client (newest first) and notes; I can edit name, phone, notes; «Zəng et» opens the phone dialer.
- [ ] I can delete a client in the client detail after a confirmation: the name, phone and notes are erased for good, the appointments and my income stay with «Silinmiş müştəri». Given the client has a future appointment, then nothing is deleted and I see why (D-219, §6.11 rule 10).
- [ ] There is no limit on the number of clients (D-45).

### US-M-08 Share my booking link

- [ ] Settings → «Online qeyd» shows my link `https://sheasy.az/<slug>` (from `{WEB_DOMAIN}`), buttons «Kopyala» and «Paylaş» (system share sheet).
- [ ] Given any prerequisite is missing (display name, contact phone, at least 1 active service shown online (`isActive` and `publicVisible`, D-107), at least 1 working day, switch ON), then the screen shows a checklist of missing items with shortcuts, and the public page shows «Usta hazırda online qeyd qəbul etmir».
- [ ] The screen shows «Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir» and the contact phone (D-44: the client calls the master to cancel or reschedule).
- [ ] I can change my slug (3–30 chars, `a–z`, `0–9`, `-`); availability is checked as I type; the old link keeps working and redirects to the new one.
- [ ] I can switch online booking OFF and ON.
- [ ] I can choose a buffer between appointments for online booking: 0, 5, 10, 15, 20, 30 min (default 0).

### US-M-09 Get notified about online bookings (D-32)

- [ ] Given notifications are allowed, when a client books online, then within 60 s (p95) every logged-in device of the master shows a push «Yeni online qeyd» with service, date, time, and client name.
- [ ] On an Android phone with a secure lock screen, the locked screen does not show the client name or service; they are visible after unlock (D-48).
- [ ] Tapping the push opens the appointment detail.
- [ ] Given notifications are denied, then «Online qeyd» screen shows «Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz» with a button to system settings; bookings still appear in the calendar.

### US-M-10 Delete my account (D-46)

- [ ] Settings → «Hesabı sil» → warning → «Kodu göndər» (code to my account email) → 6-digit code → «Hesabı həmişəlik sil» (one confirmation) → all my data (profile, services, schedule, days off, appointments, clients, devices) is deleted immediately and irreversibly, my Sign in with Apple authorization is revoked (if I used Apple), my link shows «Səhifə tapılmadı», local data on the phone is deleted, and the sign-in screen opens.
- [ ] Given I am on iOS and my account has Apple sign-in, then the warning screen offers «Apple ilə təsdiqlə» (the Apple sheet is the one confirmation, no code) and «Kodu e-poçta göndər»; after a successful Apple sheet the account is deleted exactly as above; if the Apple account is not the one linked to my Sheasy account, then «Təsdiq alınmadı. Yenidən cəhd edin və ya kodu e-poçta göndərin» and nothing is deleted.
- [ ] Given a wrong code, then «Kod yanlışdır» and nothing is deleted.

### US-M-11 Call or message a client from an appointment (D-57, D-60)

As a master, I want to call a client or open WhatsApp with a ready reminder in one tap, so that I can remind clients without typing and without paid SMS.

- [ ] On every appointment card on Home and in the Calendar, when the client has a phone, I see two buttons: «Zəng et» (opens the phone dialer) and «Mesaj» (opens WhatsApp chat with this client); each is at least 44 × 44 pt; tapping the rest of the card still opens the appointment detail.
- [ ] In the appointment detail, when the client has a phone, I see «Zəng et» and «Mesaj».
- [ ] For a `scheduled` appointment, «Mesaj» opens WhatsApp with the reminder text already typed (client name, service, date, time, my name); I can edit it in WhatsApp before sending; Sheasy sends nothing itself.
- [ ] For a `completed`, `no_show` or `cancelled` appointment, «Mesaj» opens the chat without text.
- [ ] Given WhatsApp is not installed, then the `wa.me` link opens in the browser.
- [ ] Given the client has no phone, then neither button is shown.

### US-M-12 Contact phone (D-56)

- [ ] Settings → Profile has «Telefon nömrəniz» (`+994 XX XXX-XX-XX`), editable, not verified.
- [ ] Given the phone is empty, then the «Online qeyd» checklist shows «Telefon nömrənizi yazın» and the booking page does not accept bookings (the client must be able to call me, D-44).

### US-M-13 See my income for a period (D-381)

As a master, I want to see how much I earned for a day, a week, a month and for dates I choose, so that I do not count by hand.

- [ ] Under the «Bu gün» tiles Home has a card «Gəlir · bu ay» with the income of the current month; a tap opens the screen «Gəlir» on «Ay». A tap on the tile «Məbləğ» opens it on «Gün» (today).
- [ ] The screen has «Gün», «Həftə», «Ay» and «Tarix», arrows to earlier periods, the sum, the number of appointments and the line «Yalnız «Tamamlandı» qeydlər sayılır».
- [ ] «Tarix» lets me choose two dates, both included, up to 366 days; future days cannot be chosen.
- [ ] Given I complete an appointment, return it, mark it «Gəlmədi» or correct its price, then the tile, the card and the screen show the new sum without a manual refresh.
- [ ] Given there is no network, then I see the last loaded sum with «Məlumatlar köhnə ola bilər», or an error with «Yenidən cəhd et», never «0 ₼» instead of an error.

### US-C-01 Book online (D-31, D-33, D-44)

As a client, I want to book a master through their link without an app or account.

- [ ] Opening `https://sheasy.az/<slug>` shows the master's name, sectors, and active services shown online (`publicVisible`, D-107) with duration and price («45 dəq · 30 ₼»).
- [ ] After choosing a service, I see dates for the next 30 days; dates without free slots (incl. the master's days off, fully booked days, non-working weekdays) are disabled without a reason; for a chosen date I see free start times; times inside the master's breaks are never offered.
- [ ] I enter name and phone (`+994`) and tap «Qeydiyyatı təsdiqlə». There is no checkbox: under the button one line says that by confirming the booking I agree to the Privacy Policy, with a link to it; tapping the button is the consent (D-382, FB-21).
- [ ] Given the slot is still free, then I see the confirmation: «Qeydiyyatınız təsdiqləndi», master name, service, date, time, price, and the master's phone with the hint «Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin».
- [ ] There is no cancel or reschedule button or link anywhere for the client (D-44).
- [ ] Given someone took the slot in the meantime, then I see «Bu vaxt artıq tutulub. Başqa vaxt seçin» and the slot list refreshes.
- [ ] Given the master switched booking off or has no prerequisites, then I see «Usta hazırda online qeyd qəbul etmir» and no form.
- [ ] Given any booking limit is reached, then I see one generic message «İndi online yazılmaq alınmadı. Ustaya özünüz bildiyiniz yolla yazın» (TECH-136), whatever the limit (D-48).
- [ ] Times are shown in Baku time; if my device time zone is not Asia/Baku, the label «Bakı vaxtı ilə» is shown next to times.
- [ ] Page language: AZ by default, switch AZ / RU / EN.

## 5. Key flows

### 5.1 Sign-in / sign-up → onboarding (D-56)

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  participant API as Backend
  participant MAIL as Email provider (EmailSender)
  participant G as Google / Apple
  M->>API: GET /v1/public/legal
  API-->>M: 200 {termsVersion, privacyPolicyVersion}
  alt Email
    M->>API: POST /v1/auth/email/start {email, locale}
    API->>API: normalize, cooldown, per-address / per-IP / global daily caps
    API->>MAIL: send 6-digit code (code never logged)
    API-->>M: 202 {challengeId, expiresInSeconds=600, resendAvailableInSeconds=60}
    M->>API: POST /v1/auth/email/verify {challengeId, code, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}
  else Google (iOS, Android)
    M->>G: Google Sign-In SDK
    G-->>M: idToken
    M->>API: POST /v1/auth/google {idToken, locale, accepted*}
  else Apple (iOS only)
    M->>G: Sign in with Apple (nonce = SHA-256(rawNonce))
    G-->>M: identityToken, authorizationCode
    M->>API: POST /v1/auth/apple {identityToken, authorizationCode, rawNonce, locale, accepted*}
    API->>G: exchange authorizationCode → Apple refresh token (stored encrypted, for revoke)
  end
  API->>API: find identity / user by email / else create user + business + owner membership + slug usta-xxxxxx (+ events)
  API-->>M: 200 {accessToken, refreshToken, ..., isNewUser}
  M->>API: GET /v1/me
  Note over M: isNewUser or onboardingCompletedAt = null → onboarding
  M->>API: PATCH /v1/me/profile {sectors}                     (or skip)
  M->>API: PATCH /v1/me/profile {displayName, contactPhone}   (or skip) → slug regenerated from name
  M->>API: PUT /v1/me/working-hours {days}                    (or skip)
  M->>API: PATCH /v1/me/profile {onboardingCompleted=true}
```

### 5.2 Setup → share → client books → push → calendar

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  actor C as Client (browser)
  participant W as Web sheasy.az (Next.js)
  participant API as Backend api.sheasy.az
  participant FCM as FCM
  M->>API: POST /v1/services (≥1)
  M->>API: PUT /v1/me/working-hours (hours + breaks)
  M->>API: POST /v1/me/days-off (optional)
  M->>API: POST /v1/devices {fcmToken, platform}
  M->>API: GET /v1/me → bookingReadiness.ready=true, publicUrl
  M-->>C: shares https://sheasy.az/<slug> (WhatsApp / Instagram)
  C->>W: GET /<slug>
  W->>API: GET /v1/public/masters/{slug} + X-Internal-Key (SSR, no cache: no-store)
  C->>API: GET /v1/public/masters/{slug}/slots?serviceId&from&to (browser)
  C->>API: POST /v1/public/masters/{slug}/bookings + Idempotency-Key + X-Device-Id (+ captchaToken if captchaRequired)
  API->>API: per-business lock, re-check slot vs schedule, limits → appointment(source=online, status=scheduled), client find-or-create, event booking.created
  API-->>C: 201 confirmation (with master phone and address, if set)
  API-)FCM: push to all master devices (async, after commit)
  FCM-)M: «Yeni online qeyd»
  M->>API: GET /v1/appointments/{id} (tap on push)
```

### 5.3 Master cancels an online booking

1. Master opens appointment (badge «Online») → «Ləğv et» → confirm.
2. `POST /v1/appointments/{id}/status {status: cancelled}` → 200.
3. Slot is free for online booking immediately.
4. No message is sent to the client (D-32). Mobile shows the hint and «Zəng et» (tel: client phone).

### 5.4 Master adds a vacation that has bookings (D-43)

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  participant API as Backend
  M->>API: POST /v1/me/days-off {startDate: 2026-12-20, endDate: 2027-01-05, label: "Məzuniyyət"}
  API->>API: per-business lock, validate, no overlap with other days off
  API-->>M: 201 DayOff
  Note over API: existing appointments untouched; slots on these dates disappear immediately
  M->>API: GET /v1/me/schedule-conflicts?from=2026-12-20&to=2027-01-05
  API-->>M: 200 {total: 3, items: [... reason=day_off]}
  M-->>M: conflicts sheet: list, «Zəng et», tap → appointment detail (edit / cancel)
```

The same `GET /v1/me/schedule-conflicts` (default range) is called after saving weekly working hours and when the Work schedule screen opens.

## 6. Rules

### 6.1 Phone numbers

1. Format everywhere in API and DB: E.164 `+994` + 9 digits, regex `^\+994[0-9]{9}$`. UI format: `+994 XX XXX-XX-XX`.
2. **Master contact phone** (`businesses.contact_phone`, D-56): optional profile field, any `+994` + 9 digits (landlines allowed), **not verified**; shown to clients on the booking confirmation (D-44); required for booking readiness (§6.7). The phone plays no role in sign-in.
3. Client phone on online booking: must be an AZ mobile number — the 2 digits after `+994` are in the backend configuration list `ALLOWED_MOBILE_PREFIXES`, default `10,50,51,55,60,70,77,99` (D-48), else `400 PHONE_NOT_ALLOWED` (the master must be able to call / WhatsApp the client). The list is configuration, not code. Observed: the default values match Leyla's knowledge (Azercell 10/50/51, Bakcell 55/99, Nar 70/77, Naxtel 60) but were **not verified against an official source**; Rufat verifies them before production (R1-06 checklist). Client phone on manual appointment: any `+994` + 9 digits, optional.
4. Web and mobile validate format and use the same prefix list only as a hint; the backend decides.
5. In logs phones are masked as `+99450***4567` (first 6 and last 4 characters kept).

### 6.2 Sign-in by email code (D-56)

There is **no password** in Sheasy. Reasoning (analyst recommendation; security ✅ Leyla; confirmed by Tural 2026-11-29, Q-64 closed):

- masters do not need to invent and remember a password; a returning master on the same phone never signs in again for as long as they open the app at least once in 30 days (§6.4);
- no password database to leak, no credential stuffing, no reset flow, no lockouts that an attacker can trigger, no common-password list, no Unicode normalization traps;
- Google and Apple give a one-tap path; the email code is the universal path and the recovery path at the same time;
- cost: every new-device sign-in depends on email delivery — mitigated by Google/Apple as alternatives, by the 30-day sliding session and by the daily cap alert (rule 7).

Rules:

1. **Email normalization**: trim, lower-case the whole address; ASCII only; ≤ 254 chars; after normalization must match `^[a-z0-9._%+-]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$`, else `400 VALIDATION_ERROR` (`field = email`). Dots and `+tags` are kept (no Gmail folding): `a.b@gmail.com` and `ab@gmail.com` are different accounts in Sheasy.
2. **One flow** for sign-in and sign-up: `POST /v1/auth/email/start {email, locale}` always answers `202 {challengeId, expiresInSeconds: 600, resendAvailableInSeconds: 60}` for a valid address, whether an account exists or not (no enumeration).
3. Code: 6 digits from a CSPRNG (leading zeros allowed), stored in Redis only as SHA-256(code + `OTP_PEPPER` + challengeId), TTL **600 s** (confirmed by Leyla, Q-68 a closed): email delivery is slower than SMS, so 10 min instead of the former 5 min. Single use.
4. Resend: not earlier than **60 s** after the previous send for the same address + purpose → `429 OTP_RESEND_TOO_EARLY` with `Retry-After`. A new request invalidates the previous challenge of the same address + purpose.
5. Per address: max **5** emails per rolling 60 min (`OTP_ADDR_HOURLY`) and **10** per rolling 24 h (`OTP_ADDR_DAILY`), all purposes together → `429 OTP_SEND_LIMIT` with `Retry-After`.
6. Per IP: max **10** code requests per rolling 60 min (`OTP_IP_HOURLY`) and **30** per rolling 24 h (`OTP_IP_DAILY`) (all purposes) → `429 RATE_LIMITED`. Accepted risk (Leyla): false blocks behind mobile carrier NAT; watched with the metric of rule 12, the values are raised by configuration if needed.
7. **Global daily email cap**: at most `EMAIL_DAILY_CAP` code emails per local day (Asia/Baku), default **500**. When reached → `429 RATE_LIMITED`, `Retry-After` = seconds until the next local midnight (≥ 1); Google and Apple sign-in keep working. Alerts: one `WARN` event `email_daily_cap{level=50}` at 50 % and one `ERROR` event `email_daily_cap{level=100}` at 100 % per day, routed by R1-06 to the team alert channel. The cap must not exceed the daily quota of the provider plan chosen by Qabil. **Raise without deploy (F-04):** the effective cap is the Redis key `cfg:email_daily_cap` when it holds an integer 1–100000, else `EMAIL_DAILY_CAP`; the backend re-reads it at most every 60 s; how and who sets it is the R1-06 runbook item (§8.1). Accepted risk (Leyla, F-04): a distributed attacker can exhaust the cap and stop email sign-in until midnight; Google and Apple keep working. App attestation on `/auth/email/start` (Firebase App Check: App Attest / Play Integrity) and bounce handling are planned after R1.
8. Verify `POST /v1/auth/email/verify {challengeId, code, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}`: unknown, expired or used challenge → `400 OTP_EXPIRED`; wrong code → `400 OTP_INVALID` with `details.attemptsLeft` (2, 1); the 3rd wrong code deletes the challenge and locks the address + purpose for **600 s** → `429 OTP_ATTEMPTS_EXCEEDED` (`Retry-After: 600`); while locked, both start and verify for that address + purpose → `429 OTP_ATTEMPTS_EXCEEDED`. **30** wrong codes per IP per rolling 60 min (`OTP_VERIFY_IP_HOURLY`) → `429 RATE_LIMITED`. Hash comparison is constant-time. **Atomicity (F-02):** lock check, comparison, attempt increment, single use and lock creation are one Redis Lua script (`data-models.md` §14) for every purpose: of any number of parallel wrong verifies on one challenge at most 3 are evaluated, and of parallel correct verifies exactly one succeeds.
9. Correct code → the challenge is deleted, then: user with `users.email = email` exists → session, `isNewUser = false`, `last_login_at = now()`, accepted versions ignored; else → legal check (§6.16) → account creation (§6.18) with `email_verified_at = now()` → session, `isNewUser = true`. On `LEGAL_VERSION_MISMATCH` the challenge stays valid and its attempt counter is unchanged.
10. **Email sending** is an abstraction `EmailSender.send(EmailMessage{to, subject, textBody, htmlBody, tag})` with implementations `stub` (dev/test: keeps messages in memory for tests, logs only the masked address) and one production adapter for the provider chosen by Qabil (R1-06, config `EMAIL_PROVIDER`, `EMAIL_PROVIDER_API_KEY`, `EMAIL_FROM` = `Sheasy <no-reply@sheasy.az>`). Timeout 5 s, no retry inside the request. Provider error or timeout → `503 EMAIL_SEND_FAILED`, the challenge is deleted, the per-address and global counters are not incremented (the per-IP counter is). Requirements for the provider (Qabil): EU or US region with a DPA, SPF + DKIM + DMARC for `sheasy.az`, a plan whose daily quota ≥ `EMAIL_DAILY_CAP`, no click tracking and no open tracking for these emails.
11. Email texts by `locale` — §9 keys `email_code_*`, `email_delete_*`, `email_change_current_*`, `email_change_*`, `email_changed_*`; every email that carries a code ends with the «if this was not you» line (F-12). The code is in the body, never in the subject.
12. The code is never logged, never returned, never stored in plain text; emails are logged only masked (`a***@gmail.com`). Metric `auth_code_request_total{purpose, result}` with `result ∈ {sent, rejected, send_failed}`.
13. **Limits are configuration (F-04)**, never constants in code; keys and defaults: `OTP_ADDR_HOURLY=5`, `OTP_ADDR_DAILY=10`, `OTP_IP_HOURLY=10`, `OTP_IP_DAILY=30`, `OTP_VERIFY_IP_HOURLY=30`, `OTP_USER_DAILY=5` (§6.15, §6.20), `SOCIAL_IP_15MIN=20` (§6.3 rule 7), `EMAIL_DAILY_CAP=500`. Every `429` of sign-in, email-change, deletion-code and logout-all endpoints increments `auth_rate_limited_total{reason}`, `reason ∈ {resend_too_early, addr_hourly, addr_daily, user_daily, attempts_locked, ip_hourly, ip_daily, verify_ip, global_cap, social_ip, logout_all}`.

### 6.3 Sign in with Google and Apple; account linking (D-56)

1. Platforms: iOS shows Apple, Google, email (Apple first, App Store guideline 4.8); Android shows Google and email. The backend accepts every method from any client.
2. **Google** `POST /v1/auth/google {idToken, locale, accepted*}`: the ID token is verified locally — RS256 signature with Google JWKS (`https://www.googleapis.com/oauth2/v3/certs`, cached per `Cache-Control`, max 24 h; unknown `kid` → one refetch), `iss ∈ {accounts.google.com, https://accounts.google.com}`, `aud ∈ GOOGLE_CLIENT_IDS` (iOS client id and the server/web client id used by Android), `azp` — when present — `∈ GOOGLE_AZP_CLIENT_IDS` (iOS client id and every Android OAuth client id: debug, upload and Play App Signing SHA-1) (F-13), `exp > now − 60 s`. Any failure → `401 SOCIAL_TOKEN_INVALID`. No `email` or `email_verified ≠ true` → `401 SOCIAL_EMAIL_UNVERIFIED`. JWKS cannot be fetched and nothing is cached → `503 PROVIDER_UNAVAILABLE`. No nonce in R1 (accepted by Leyla, Q-68 c); if the pinned `google_sign_in` version can pass a nonce, mobile passes it and the backend checks it (Ivan checks the version, UI-21). ⚠️ Assumption (needs confirmation, Leyla, Q-71): a separate `GOOGLE_AZP_CLIENT_IDS` list, because on Android the token `azp` is the Android client id, which is not in `GOOGLE_CLIENT_IDS`; checking `azp` against `GOOGLE_CLIENT_IDS` as written in the review would reject every Android sign-in.
3. **Apple** `POST /v1/auth/apple {identityToken, authorizationCode, rawNonce, locale, accepted*}`: verified locally — signature with Apple JWKS (`https://appleid.apple.com/auth/keys`, cached as above), `iss = https://appleid.apple.com`, `aud = APPLE_BUNDLE_ID`, `exp > now − 60 s`, `nonce` claim = lower-case hex SHA-256 of `rawNonce` (32–128 chars). Failure → `401 SOCIAL_TOKEN_INVALID`. The app sends no name to the server; it uses the name from the Apple sheet (first sign-in only) and from Google only to pre-fill onboarding.
4. **Apple token for revocation**: on every successful Apple sign-in the backend exchanges `authorizationCode` at `https://appleid.apple.com/auth/token` (client secret = ES256 JWT signed with `APPLE_PRIVATE_KEY`, `kid = APPLE_KEY_ID`, `iss = APPLE_TEAM_ID`, `sub = APPLE_BUNDLE_ID`, `aud = https://appleid.apple.com`, lifetime 5 min) and stores the returned refresh token encrypted (AES-256-GCM, `APPLE_TOKEN_ENC_KEY`; AAD = `auth_identities.id`; stored as `v1:` + base64; format in `data-models.md` §2) in `auth_identities.apple_refresh_token_enc`, replacing the old value. At startup `APPLE_TOKEN_ENC_KEY` must base64-decode to exactly 32 bytes, else the app fails to start (every profile in which the key is set; required in `stg`/`prod`). Exchange timeout 5 s; a failed exchange does **not** fail the sign-in — it is logged as `WARN apple_token_exchange_failed` (no token values) and counted in `apple_token_exchange_total{result}` (accepted by Leyla, Q-68 d). Alert (R1-06): share of `result="failed"` > 5 % over the last 60 min with at least 20 exchanges in that window; same alert for `apple_revoke_total{result="failed"}` (§6.15).
5. **Resolution and linking** (same for Google and Apple), inside one transaction:
   1. identity `(provider, sub)` exists → its user (update `last_used_at`, `users.last_login_at`);
   2. else the token has a verified email and a user with `users.email` = that email (normalized, rule §6.2.1) exists:
      - the email is **trusted** (F-03) → create the identity for that user (**automatic linking by verified email**), sign in. Trusted = Google: email ends with `@gmail.com` or `@googlemail.com`, or the token has a `hd` claim equal to the email domain (Google Workspace); Apple: email ends with `@privaterelay.appleid.com`, `@icloud.com`, `@me.com`, `@mac.com`, `@gmail.com` or `@googlemail.com`;
      - otherwise → `409 EMAIL_SIGN_IN_REQUIRED` (no `details`), nothing is created or linked; mobile shows `err_email_sign_in_required` and opens the Email screen pre-filled with the address from the provider SDK. The master signs in by email code; the provider identity stays unlinked (linking from Settings is out of scope in R1), so the same 409 repeats on later attempts with this provider. Reason: for other domains `email_verified` may only mean that the provider checked the address once; the address may have changed owner. The account key of a provider identity is always `sub`, never the email;
   3. else the token has a verified email (trusted or not) → legal check (§6.16) → account creation (§6.18) with `users.email` = that email, `email_verified_at = now()`, `email_is_private_relay = (email ends with @privaterelay.appleid.com)`, plus the identity → `isNewUser = true`;
   4. else → `401 SOCIAL_EMAIL_UNVERIFIED`.
   A Google or Apple account is linked to at most one user (`UNIQUE (provider, provider_subject)`); a user has at most one Google and one Apple identity (`UNIQUE (user_id, provider)`); if rule 5.2 would add a second Google identity to the same user, the user is signed in and the new identity is **not** linked (logged as `WARN identity_link_conflict`).
6. **Apple «Hide My Email»**: the relay address `…@privaterelay.appleid.com` becomes `users.email`. Sheasy emails to it are delivered only if `sheasy.az` and `no-reply@sheasy.az` are registered in Apple Developer → Sign in with Apple for Email Communication (R1-06 checklist). A relay account is not linked to a Google account with the real email (different emails) — the master can change the email to the real one (§6.20); then a later Google sign-in links automatically if the real email is trusted (rule 5.2), otherwise it answers `409 EMAIL_SIGN_IN_REQUIRED`.
7. Rate limit for Google + Apple together (incl. the Apple confirmation of account deletion, §6.15): **20** attempts per IP per rolling 15 min (`SOCIAL_IP_15MIN`) → `429 RATE_LIMITED`.
8. Not in R1: unlinking or linking a provider from Settings, Apple server-to-server notifications (`consent-revoked`, `account-delete`, `email-disabled`), Google RISC events (accepted by Leyla, Q-68 f; consequence: a master who revokes Sheasy in the Apple ID settings stays signed in; subscribing to `consent-revoked` / `account-delete` is planned for R1.1).
9. No backend profile (dev, test, stg, prod) bypasses provider token verification; tests use test keys served from a mocked JWKS endpoint (F-11).

### 6.4 Sessions

1. Access token: JWT RS256, TTL **900 s**, claims `sub` (user id), `iat`, `exp`, `jti`; header `kid`. No email or phone in the token.
2. The JWT filter loads the user on every authenticated request: unknown (deleted) user → `401 UNAUTHORIZED`; token with `iat` < `users.tokens_valid_after` (truncated to seconds) → `401 UNAUTHORIZED`.
3. Refresh token: opaque 256-bit random, stored in Redis as SHA-256 hash, TTL **30 days**, **rotated on every refresh**; each new token gets a new 30-day TTL (sliding session).
4. Reuse of a rotated refresh token: if presented within **30 s** after its rotation (network retry), the server rotates again — issues a new pair — without revoking the family; the refresh token issued at the previous rotation is marked **`superseded`** and kept until the end of its own TTL (F-05). Presented later than 30 s, or presenting a `superseded` token at any time → reuse: all sessions of the user are revoked and `tokens_valid_after = now()` (so access tokens die too) → `401 INVALID_REFRESH_TOKEN`. Reason: an attacker who refreshed inside the 30 s window must not silently keep the session while the victim is logged out. Mobile runs at most one refresh at a time (UI-20), so a legitimate app never presents a superseded token. (Accepted by Leyla with this refinement, Q-60 a.)
5. Max **10** active sessions per user; the 11th sign-in revokes the oldest.
5a. **Sessions older than `tokens_valid_after`** (D-83): on refresh the server reads `users.tokens_valid_after` from the database; if the family of the presented token started before it (family start = its score in `rt:user:{userId}`, epoch ms; strict `<` in ms, because sign-up writes `tokens_valid_after` and issues the first family in the same ms), the family is removed from `rt:user:{userId}` and the answer is `401 INVALID_REFRESH_TOKEN` — **without** the reuse revocation of rule 4, so an old token cannot end sessions started after it. This makes every revocation that sets `tokens_valid_after` (rule 4 reuse, rule 8 logout-all, §6.20 email change, support commands) safe even when the Redis cleanup after it fails.
6. Every successful sign-in (email, Google, Apple) creates a new session (family). The same `AuthSessionResponse` is returned by all three methods.
7. Mobile stores tokens only in `flutter_secure_storage` with iOS `KeychainAccessibility.first_unlock_this_device` (readable by a background push refresh after the first unlock; never copied to backups or a new phone) and Android encrypted storage (F-10); the last used email for pre-fill is kept in the same secure storage (key `sheasy_last_email`).
8. **Log out on all devices** (F-06) `POST /v1/auth/logout-all` (Bearer, no body) → `tokens_valid_after = now()` (the caller's access token dies too) and every `devices` row of the user is deleted in one transaction; after commit `rt:user:{userId}` is deleted, which invalidates every refresh family of the user at once (a token is valid only while its family is in that set; the `rt:{hash}` entries are not deleted and expire by their own TTL ≤ 30 days) → `204`; if Redis still fails after 3 retries → `500 INTERNAL_ERROR`, and rule 5a already rejects every old refresh token; limit **5** calls per user per rolling 60 min → `429 RATE_LIMITED`. It is the remote way to throw a thief out of a stolen phone (there is no password to change): the master signs in on another phone by email code and taps «Bütün cihazlardan çıx». Logged `INFO sessions_revoked_all` with the user id only.
9. **Per-user request limit** (TECH-09): every authenticated request (valid Bearer token; public and auth routes without a token are not counted) counts in one fixed 60 s window per user, limit **300** → `429 RATE_LIMITED` without `details`, with `Retry-After` (seconds to the end of the window). It is checked before the endpoint's own limits and before the body is validated. Redis key `rl:api:{userId}` (data-models §14). Unlike the other Redis limits, this one fails open (Leyla F-1): if Redis is unavailable the request is served without the check, the miss is counted in the metric `sheasy.ratelimit.api.fail_open` and logged as a warning. All other limits stay fail closed (`500`).
10. **Large list export signal** (TECH-44, Leyla CLIENT-01 F-2): a signal, not a limit. The items returned by `GET /v1/clients`, `GET /v1/clients/{clientId}/appointments` and `GET /v1/appointments` are summed per user in a fixed 60 min window (Redis `rl:export:{userId}`). The request that brings the sum to **10 000** increments the metric `sheasy.list.export.large` and logs one `WARN list_export_large userId=… items=…` (no client data); the response is unchanged. Redis errors only skip the count. Devops alerts on any increase of the metric.

### 6.5 Profile and onboarding

1. `displayName`: optional; when set, it follows the master-name rule (§6.11 rule 9a: NFC, whitespace collapse and trim, invisible characters → `400 VALIDATION_ERROR {field: displayName, code: format}`, 2–60 code points, letters, spaces, `-`, `'`, `.`). Empty string → `null` (cleared). The name is shown on the public booking page, so it must not contain a brand token (TECH-17, anti-impersonation): the name is folded as in §6.6 rule 6 (AZ and RU letters to Latin, lower case), then decomposed (Unicode NFKD) with combining marks removed (`é → e`, fullwidth `Ｓ → s`), split into words at every character other than `a–z`, `0–9`, and checked with the brand-token rule of the slug (`sheasy`, `birbank`, `kapitalbank`, `birpay`; D-78, D-79, `docs/SECURITY.md` «Public slug»). A match → `400 VALIDATION_ERROR` with `{field: displayName, code: reserved}`, nothing is saved. Blocked: «Kapital Bank», «Sheasy Support», «Bir Bank», «Kapital Banka», «S.h.e.a.s.y», «Шеасы» (folds to `sheasy`). Allowed: «Lash Easy», «Polish Easy», «Ayshe Asya», «Sabir Bank». The check runs only when `displayName` is set by `PATCH /v1/me/profile`; names saved before this rule are not checked or changed (no migration).
2. `contactPhone`: optional; `^\+994[0-9]{9}$`; empty string or `null` → `null` (cleared); not verified (§6.1 rule 2).
3. `sectors`: array of 0–13 unique codes: `manicure, hair_cut, hair_color, eyelash, cosmetology, massage, makeup, barber, tattoo, fitness, yoga, pilates, other` (D-41).
4. `locale`: `az | ru | en`, default `az`; set at account creation from the sign-in request `locale`, changed in Settings via `PATCH /v1/me`. Used for push and emails.
5. `timezone`: always `Asia/Baku` in R1 (not editable).
6. `onboardingCompletedAt`: `null` until the client sends `onboardingCompleted=true`; cannot be reset.
7. Greeting rule (D-20): Home uses the first word of `displayName`; if `null`, greeting without a name.
8. Onboarding name pre-fill: from the Google account name or the Apple full name (first Apple sign-in only), on the device only; nothing is saved until the master confirms.
9. `address` (FB-11, D-137): optional; NFC, every run of whitespace → one space, trim; empty or `null` → `null`. 5–200 code points (`too_short` / `too_long`; more than 1000 raw UTF-16 units → `too_long`). Invisible characters → `format` with the same emoji exceptions as a client name (§6.11 rule 9b step 4, one shared check); no letter or digit at all → `format`; `://`, `www.` (any case), `@` or 9 or more digits separated only by spaces, hyphens, dashes or round brackets → `pattern` (D-166). `addressVisibility`: `after_booking` (default, D-138) — the address is only in the `201` of an online booking; `public` — also on the booking page while online booking is available. Clearing the address in the app sends `after_booking` (D-162). The address is never logged. Full rules: `specs/tasks/FB-11-master-address.md`.

### 6.6 Slug and public link

1. Public link format: `https://{WEB_DOMAIN}/<slug>` = `https://sheasy.az/<slug>`. Web redirects it to `https://sheasy.az/<locale>/<slug>` with 307 (locale from `NEXT_LOCALE` cookie, else `Accept-Language` among az/ru/en, else `az`). `/{locale}/{slug}` is the canonical URL (D-41).
2. Format: 3–30 chars, regex `^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$` (lowercase latin, digits, single hyphens, no leading / trailing hyphen). Input is lower-cased before validation.
3. Reserved (cannot be taken, `400 SLUG_RESERVED`): `az, ru, en, api, app, www, admin, root, blog, legal, privacy, terms, support, help, faq, about, contact, pricing, qiymet, tseny, login, logout, register, signup, signin, account, settings, booking, book, bookings, master, masters, usta, sheasy, static, assets, public, images, img, cdn, mail, status, docs, dashboard, null, undefined, birbank, kapitalbank, kapital, official, rasmi`, and any slug starting with `sheasy-` or `support-` (anti-impersonation, D-48).
4. Uniqueness: global, across current **and historical** slugs (a slug once used is never given to another master, even after account deletion).
5. Initial slug at registration: `usta-` + 6 random chars `[a-z0-9]` (e.g. `usta-k3f9x2`), flag `slugCustomized=false`.
6. Auto-regeneration: when `displayName` is set and the current slug is still the random initial one (`slugCustomized=false` and slug matches `^usta-[a-z0-9]{6}$`), backend generates a slug from the name: transliterate (AZ: `ə→e, ı→i, i̇→i, ö→o, ü→u, ş→s, ç→c, ğ→g`; RU Cyrillic: `а→a б→b в→v г→g д→d е→e ё→yo ж→zh з→z и→i й→y к→k л→l м→m н→n о→o п→p р→r с→s т→t у→u ф→f х→kh ц→ts ч→ch ш→sh щ→shch ъ→'' ы→y ь→'' э→e ю→yu я→ya`), lower-case, every other char → `-`, collapse hyphens, trim, cut to 30. If the result is invalid, reserved or taken, append `-2` … `-99`; if still taken or reserved, keep the random slug. Later name changes never change the slug automatically.
7. Manual change: `PUT /v1/me/profile/slug`; sets `slugCustomized=true`; max **3 changes per rolling 30 days** (`429 SLUG_CHANGE_LIMIT`); auto-regeneration does not count.
8. Old slugs keep working: public API returns the master with `slug` = current; web issues 308 redirect from old to current slug.
9. Availability check: `GET /v1/me/profile/slug-availability?slug=` → `{slug, available, reason}`; rate limit 30 requests / min / user.
10. Public page without cache (TECH-62, TECH-65): the API answers `GET /v1/public/masters/{slug}` with `Cache-Control: no-store`, and the web server fetches the profile, slots and bookings with `cache: 'no-store'`, `404` included. After account deletion, a support block, switching booking off, a hidden service or a hidden or removed address, the next page load shows the new state. Search engines may keep their own copy for a while (D-170). Booking POST always re-checks and fails correctly.
11. Support block (SUP-T5, D-76): for impersonation or someone else's phone, support has an engineer set `businesses.blocked_at` via SQL (support runbook). A blocked master's current and historical slugs answer on `GET /v1/public/masters/{slug}`, `GET …/slots` and `POST …/bookings` with `404 MASTER_NOT_FOUND`, the same body as an unknown slug (no hint of the block); no new online bookings. The master's app keeps working (own data, email change, account deletion); `PATCH /v1/me/profile` (including `bookingEnabled`) cannot lift the block, and the master is not shown that the page is blocked. The slugs stay reserved and cannot be taken by another master. The next page load shows the block (no page cache, rule 10). Clearing `blocked_at` makes the page public again.

### 6.7 Booking readiness

The public page accepts bookings only when **all** are true (`bookingReadiness.ready`):

| Code in `missing[]` (fixed order) | Condition |
|---|---|
| `display_name` | `displayName` is not null |
| `contact_phone` | `contactPhone` is not null — the client must be able to call the master to cancel or reschedule (D-44); ⚠️ Assumption (needs confirmation, Nigar, Q-67) |
| `services` | ≥ 1 service with `isActive=true` and not deleted |
| `working_hours` | ≥ 1 weekday with `isWorking=true` |
| `booking_disabled` | `bookingEnabled=true` (default `true`) |

Days off do not affect readiness (a master on vacation stays "ready"; the dates simply have no slots).

When not ready: public profile returns `200` with `bookingAvailable=false` and `services=[]`; slots and bookings return `409 BOOKING_UNAVAILABLE`.

### 6.8 Services

1. `name`: 1–60 chars after trim; unique per master, case-insensitive, among non-deleted services (`409 SERVICE_NAME_EXISTS`).
2. `durationMinutes`: integer 15–480, multiple of 5.
3. `priceAmount`: decimal string `^\d{1,5}(\.\d{1,2})?$`, value 0.00–10000.00; `currency` always `AZN`.
4. `isActive`: default `true`. Inactive → hidden from public page and from the create-appointment picker; still listed in Settings.
5. Delete = soft delete (`deleted_at`); hidden everywhere; appointments keep their snapshot.
6. No limit on the number of services per master (D-45). The error code `SERVICE_LIMIT_REACHED` does not exist.
7. Sorting: by `createdAt` ascending (public page and lists).

### 6.9 Work schedule (D-43)

The schedule has four parts: weekly working hours, breaks inside working hours, special hours on one date (FB-10, D-136, D-152), and days off by date. Effective working time of a local date `D`:

```
if D is inside any day-off range of the master → no working time
else if D has a special day S → [S.start, S.end) minus every break of S
else if weekday(D) is not a working day → no working time
else → [start, end) of weekday(D) minus every break [bStart, bEnd) of weekday(D)
       = 1 to 4 disjoint working intervals
```

A special day is always a working day: its own working period and 0–3 breaks, with the same time rules as a weekday (§6.9.1 rules 2–3). On its date it replaces the weekly hours completely, so it can shorten the day, lengthen it or open a weekly non-working day. A closed date is a day off (§6.9.2). A date never has both: `PUT /v1/me/special-days/{date}` on a single-date day off deletes that day off, inside a longer day off → `409 DAY_OFF_OVERLAP`; creating or changing a day off deletes the special days of its dates. `today ≤ date ≤ today + 365`. Full rules: `specs/tasks/FB-10-partial-working-day.md`.

#### 6.9.1 Weekly working hours and breaks

1. Weekday `1`=Monday … `7`=Sunday; local time Asia/Baku. Each weekday is either non-working (`isWorking=false`) or working with one working period `start–end` and 0–3 breaks.
2. All times `HH:mm` on a 15-minute grid (`mm ∈ {00,15,30,45}`), `00:00 ≤ start < end ≤ 23:45`. No overnight periods.
3. Breaks: each `bStart < bEnd`; strictly inside the working period: `start < bStart` and `bEnd < end`; breaks of one day do not overlap (`prev.bEnd ≤ next.bStart` after sorting; touching breaks are allowed and stored separately). Max **3** breaks per day (D-49).
4. Non-working day carries no times and no breaks.
5. `PUT /v1/me/working-hours` replaces the whole week atomically, under the per-business lock; weekdays missing from `days` = non-working. Response always has 7 days sorted, breaks sorted by start.
6. Onboarding default proposal shown in UI (not saved until the master confirms): Mon–Sat 10:00–19:00 with the common break 13:00–14:00 on each of these days (on by default, the master may change or switch it off; D-147, FB-12), Sunday non-working.
7. Errors: `400 WORKING_HOURS_INVALID` with `details.weekday`, `details.reason`, and `details.breakIndex` (0-based, after sorting by start) for break errors. `reason ∈ {duplicate_weekday, not_on_grid, start_not_before_end, hours_required, hours_on_day_off, too_many_breaks, break_start_not_before_end, break_outside_hours, break_overlap}`.

#### 6.9.2 Days off

1. A day off is a date range `startDate..endDate` (local dates, inclusive); a single day has `startDate = endDate`. Optional `label` 0–60 chars after trim (e.g. «Məzuniyyət»), visible only to the master; empty → `null`.
2. On create: `startDate ≥ today`; `endDate ≥ startDate`; `endDate − startDate ≤ 365` days; `endDate ≤ today + 365`. Errors: `400 DAY_OFF_INVALID` with `details.reason ∈ {start_in_past, end_before_start, too_long, beyond_horizon}`.
3. On update (`PATCH`): the same rules apply to the resulting range, except that `startDate` may stay in the past if it is not changed (ongoing vacation). Changing `startDate` to a past date → `reason=start_in_past`. `endDate` may be moved before today (still `≥ startDate`): the range ends early and then behaves as an ended range (rule 6).
4. Ranges of one master must not overlap (inclusive dates; adjacent ranges like 01–05 and 06–10 are allowed) → `409 DAY_OFF_OVERLAP` with `details.conflictingDayOffId`.
5. Technical cap (not commercial, D-45): at most **100** current or future ranges (`endDate ≥ today`) per master → `422 DAY_OFF_LIMIT`.
6. Ended ranges (`endDate < today`) are kept until account deletion but are not returned by `GET`, and `PATCH`/`DELETE` on them → `404 NOT_FOUND`.
7. Deleting an ongoing range is allowed (the master returns early); dates from today become working again by the weekly schedule.
8. All writes take the per-business lock (same as booking creation), so a booking cannot slip into a day off being created.

#### 6.9.3 Schedule conflicts (existing appointments vs. a changed schedule)

1. Schedule changes **never** cancel, move or modify existing appointments (D-43).
2. A **conflict** is an appointment with `status = scheduled`, `startsAt ≥ now`, whose local start date `D` is in the requested range, and which:
   - `reason = day_off` — `D` is inside a day-off range; or else
   - `reason = outside_working_hours` — the appointment `[startsAt, endsAt)` is not fully inside one effective working interval of `D` (non-working weekday, before start, after end, or overlapping a break).
3. Conflicts are computed on request by `GET /v1/me/schedule-conflicts?from&to` (default `from = today`, `to = today + 365`; `today ≤ from ≤ today + 365`, `to ≥ from`, `to − from ≤ 365`; violations → `400 VALIDATION_ERROR` with `{field: from|to, code: min|max}`, PROFILE-05 rule 12). Any source (manual and online) is included: manual appointments created on purpose outside working hours also appear — the list is informational, it has no "dismiss" in R1 (D-49).
4. Response: `total` (all conflicts in range) and `items` — the first 100 sorted by `startsAt` asc, each with appointment id, times, service name, source, client (id, name, phone) and `reason`.
5. Mobile calls it after a successful `PUT /v1/me/working-hours` (default range), after a successful create/update of a day off (range = the day off, `from` clipped to today), and when the Work schedule screen opens (default range, to show the banner).
6. No push and no message to clients about conflicts (D-32). Client contact is by the master («Zəng et»).
7. Manual appointment create/edit on a day off, in a break or outside working hours is allowed without warning (§6.10 rule 5).

### 6.10 Appointments

1. Statuses: `scheduled` («Gözlənilir»), `completed` («Tamamlandı»), `cancelled` («Ləğv edildi»), `no_show` («Gəlmədi»). New appointments are always `scheduled`.
2. Allowed transitions (`POST /v1/appointments/{id}/status`):

   | From \ To | scheduled | completed | no_show | cancelled |
   |---|---|---|---|---|
   | scheduled | — | yes, if `startsAt ≤ now` | yes, if `startsAt ≤ now` | yes |
   | completed | yes | — | yes | no |
   | no_show | yes | yes | — | no |
   | cancelled | no | no | no | — |

   Other → `409 INVALID_STATUS_TRANSITION`. No automatic status changes in R1 (a past `scheduled` stays `scheduled` until the master marks it) (D-41).
3. Snapshot fields copied at creation and editable only by the master: `serviceName`, `durationMinutes`, `priceAmount`. If `serviceId` is given, missing snapshot fields default from the service. If `serviceId` is absent, `serviceName` and `durationMinutes` are required, `priceAmount` defaults to `0.00`.
4. `endsAt = startsAt + durationMinutes`; `startsAt` must be on a 5-minute boundary (manual) and 15-minute grid (online).
5. Manual create / edit: overlap with any non-cancelled appointment of the master → `409 APPOINTMENT_OVERLAP` with `details.conflicts[]`, unless the request has `allowOverlap=true`. Outside working hours, inside a break or on a day off is allowed without warning.
6. Manual `startsAt` range: from now − 365 days to now + 365 days (`400 VALIDATION_ERROR`).
7. Edit (`PATCH`) only for `scheduled` (`409 APPOINTMENT_NOT_EDITABLE`), with one exception (D-146): a `completed` appointment accepts `PATCH` with `priceAmount` only — the price changes, nothing else, no event; any other field in the body → `409 APPOINTMENT_NOT_EDITABLE`. `no_show` and `cancelled` are not editable. The price may also be sent with the status change to `completed`: `POST /v1/appointments/{id}/status {"status":"completed","priceAmount":"25.00"}`; `priceAmount` with any other status → `400 VALIDATION_ERROR {field: priceAmount, code: format}`. Full rules: `specs/tasks/FB-13-unclosed-appointments-and-completed-price.md` rules 1–8.
8. Client on create: either `clientId` (must belong to the master) or `client {name, phoneNumber?}` → find-or-create (§6.11). Exactly one of them (`400 VALIDATION_ERROR`).
9. `notes`: 0–500 chars. Never included in push or logs.
10. `source`: `manual` (created in app) or `online` (created by public booking); immutable.
11. List range: `from`/`to` local dates (`YYYY-MM-DD`), `to − from ≤ 62 days`; default sort `startsAt` asc. At most 5000 appointments per response (all statuses, after the `status` filter; TECH-44, Leyla F-1): more in the range → `400 VALIDATION_ERROR` with `{field: to, code: range_too_large}`, the client narrows the range or the filter.
12. Appointments are never hard-deleted in R1 (except with account deletion). There is no client-side cancel (D-44).
13. Technical cap against abuse (TECH-44, Leyla PROFILE-05 F-1; technical, not a tariff limit, D-45): at most **2000** `scheduled` appointments with `startsAt > now` per master. Checked after the per-business lock. Manual create with a future `startsAt`, or an edit that moves a past appointment into the future, when the master already has 2000 → `422 APPOINTMENT_LIMIT` without `details`; past appointments and edits of future ones are not limited. An online booking at the cap → `429 BOOKING_LIMIT_REACHED` (§6.13, limit type `future`, only logged).

### 6.10a Income for a period (D-381, FB-17)

1. Income of a period = the sum of `priceAmount` of appointments with status `completed` whose `startsAt` falls on a day of the period (`Asia/Baku`, both ends included), and their number. `scheduled`, `no_show` and `cancelled` do not count (D-142). An appointment with price 0 counts in the number.
2. Periods: a day; a week from Monday to Sunday; a calendar month; own dates, 1–366 days. The current period is the last one. The earliest date is 01.01.2025.
3. The app counts by itself with `GET /v1/appointments` and one shared function for the tile «Məbləğ», the card «Gəlir · bu ay», the screen «Gəlir» and the day total in the Calendar. There is no server sum in R1. Periods longer than 63 days are loaded in parts of at most 63 days; the sum is shown only when every part has answered.
4. Deleting a client does not change income (§6.11 rule 10). A completed appointment cannot be moved, cancelled or deleted (rules 2, 7 and 12 of §6.10).
5. Not in R1: expenses and profit, chart, top services, average price, export, a new tab in the bottom bar.

Full rules, texts and criteria: `specs/tasks/R1/FB-17-income-period.md`.

### 6.11 Clients

1. Client = person in one master's book. Uniqueness: `(business_id, phone_number)` when phone is present.
2. Find-or-create on appointment create (manual and online): if phone given and a client with this phone exists → link it; **the existing client name is not overwritten**; for online bookings the entered name is stored on the appointment as `bookedName` when it differs. Otherwise create a client (name, phone or `null`).
3. Without phone: always a new client (no dedup by name).
4. Edit: `name` (client-name rule 9b), `phoneNumber` (nullable, `+994` + 9 digits, unique per master → `409 CLIENT_PHONE_EXISTS`), `notes` (0–1000 chars). A phone cleared with `phoneNumber: null` stays free: the next appointment with that phone creates a **new** client (rule 2 finds no client), so the visit history of that person is split between two clients; Merging two clients is not in R1.
5. Derived fields: `visitsCount` = number of `completed` appointments; `lastVisitAt` = max `startsAt` of `completed`; `nextAppointmentAt` = min `startsAt` of `scheduled` in the future; `totalSpentAmount` = sum of `priceAmount` of `completed`.
6. List order: `lastActivityAt` desc = max(`lastVisitAt`, latest appointment `createdAt`). Search `query` (1–60 UTF-16 code units, NFC-normalized): fewer than 3 digits (after dropping one leading `0`) → case-insensitive substring of name; ≥ 3 digits and no letter → substring of name OR substring of phone digits; ≥ 3 digits **and** a letter → the letters must match the name AND the digits must match the phone (D-128: `Aysel 551` narrows the list to Aysels whose phone contains `551`). Exact parsing: CLIENT-01 rule 5. Pagination `page` (0-based), `size` default 20, max 100.
7. The query string of `GET /v1/clients` is never written to application access logs (it contains names / phone digits) (D-48).
8. No limit on the number of clients (D-45).
9. **Person-name rules** (D-123, D-139, D-140; TECH-06, TECH-47, AUD-02). The master's own name is strict (rule 9a). A client name is the master's own note and accepts any visible characters (rule 9b). The public booking page adds rule 9c. Free and Pro: identical.
   Normalization, the same for every person name, in this order:
   1. Unicode normalization **NFC** (so `s` + U+0327 combining cedilla becomes `ş`; without NFC the combining mark would fail the letter pattern of rule 9a).
   2. Every run of whitespace (including NBSP U+00A0 and line breaks) becomes one space; then leading and trailing spaces are removed.
   3. Apostrophes U+2018, U+2019, U+02BC become `'` (iOS Smart Punctuation, D-81).

   The normalized value (after steps 1–3) is what is stored and returned. `field` is the request property: `displayName`, `name`, `client.name`, `clientName`. Control characters (U+0000–U+001F except tab/LF/CR, U+007F–U+009F) are rejected earlier for every string (`code: format`, TECH-10). **Invisible characters** are every Unicode format character (category `Cf`, e.g. U+00AD soft hyphen, U+200B–U+200F, U+202A–U+202E, U+2060–U+2064, U+2066–U+2069, U+FEFF) and the Hangul fillers U+115F, U+1160, U+3164, U+FFA0. Nothing is removed silently. Notes are not names: `notes` accept U+200D (emoji joiner) and other `Cf` characters. Service names follow their own rule (§6.8).

   **9a. Master name**: `displayName` (§6.5 rule 1; D-123, kept strict by D-139). After steps 1–3, in this order:
   4. Any invisible character → `400 VALIDATION_ERROR {field: displayName, code: format}`.
   5. Length in Unicode code points: < 2 → `code: too_short`; > 60 → `code: too_long`.
   6. Pattern `^[\p{L}][\p{L} .'-]*$` (first a letter; then letters, space, `.`, `'`, `-`) → else `code: pattern`. Digits, `@`, `/`, `:`, emoji are rejected by this step.

   **9b. Client name**: the client `name` (`PATCH /v1/clients/{clientId}`), `client.name` (`POST /v1/appointments`) and `clientName` (public booking, §6.13 rule 1) (D-139, D-140). Any visible characters are allowed: letters, digits, brackets, punctuation, symbols, emoji («Kamran 2», «Leyla (salon)», «Nərmin 🌸»). A **visible character** is a letter, digit, punctuation mark or symbol (`\p{L}`, `\p{N}`, `\p{P}`, `\p{S}`, emoji included); the blank symbols U+2800, U+FFFC, U+303F, U+1D159, U+13441 and U+13442 are not (TECH-64 B-3; the list is not guaranteed complete for R1, TECH-66). After steps 1–3, in this order:
   4. `400 VALIDATION_ERROR {field, code: format}` when the name has an invisible character, five or more combining marks in a row (`\p{M}{5}`), a lone surrogate, or not a single visible character in a non-empty name (only combining marks, variation selectors or blank symbols). Two exceptions inside emoji (TECH-64 B-1, B-2; the same check applies to the master address, §6.5 rule 9): U+200D between two emoji — after an emoji (`\p{IsExtended_Pictographic}`), a skin-tone modifier U+1F3FB–U+1F3FF or U+FE0F and before an emoji, e.g. 👩‍👧, 🙂‍↔️; tag characters only in the flags of England, Scotland and Wales (U+1F3F4 + tags `gbeng` / `gbsct` / `gbwls` + U+E007F), any other tag sequence → `format`.
   5. Fewer than 2 visible characters → `code: too_short` (also an empty or whitespace-only name).
   6. More than 60 code points of any kind → `code: too_long`.

   There is no pattern step: a client name never gets `code: pattern`.

   **9c. Public booking only**: `clientName` (D-140; the name reaches the master's push and the WhatsApp reminder text). Checked only when rule 9b passed, on the name after Unicode **NFKC** (so the full-width forms `＠`, `ｗｗｗ．`, `７` count too). The name contains `://`, `www.` (any case), `@` or a phone number → `400 VALIDATION_ERROR {field: clientName, code: format}`. A phone number is 7 or more decimal digits with only whitespace or dashes between them: regex `\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}` (D-154). Dots, brackets, colons and letters break the sequence; such numbers are accepted for R1, a second number rule is TECH-66 (D-178).
   - Rejected: «Leyla 050 123 45 67», «Leyla 050-123-45-67», «(050) 123-45-67» (the part `123-45-67` has 7 digits), «Aysel 1234567», «Aysel 123 4567».
   - Allowed: «Leyla 15.30-16.00», «Aysel 12 34 56», «Leyla (3-cü mərtəbə) 2».
   - In the master's app (rule 9b alone) every name in both lists is allowed.
10. **Delete a client** (CLIENT-02, D-211, D-219; full rules in `specs/tasks/R1/CLIENT-02-delete-client.md`). Free and Pro: identical. `DELETE /v1/clients/{clientId}` → `204`; permanent, no trash.
    1. The client row is removed: name, phone, notes. The client's appointments stay with service, duration, price, time and status, so day and month amounts do not change. Their `client` becomes `null`, `bookedName` and `notes` are erased; the phone hash of the client's online bookings is erased, the consent record stays.
    2. At least one `scheduled` appointment with `startsAt > now` → `409 CLIENT_HAS_APPOINTMENTS`, nothing changes. `completed`, `no_show`, `cancelled` and past `scheduled` appointments do not block.
    3. Unknown or another master's `clientId` → `404 NOT_FOUND`.
    4. The phone is free at once: the next appointment with it creates a new client (rule 2). `clientId` of a deleted client in an appointment → `404 CLIENT_NOT_FOUND`.
    5. `Appointment.client` and `ScheduleConflict.client` are nullable. An appointment without a client keeps its time busy, can be completed, edited and given a client. The app shows `client_deleted` («Silinmiş müştəri») instead of the name, without phone and contact buttons.
    6. One `client.deleted` event with `entity_id` = `clientId` and no client data; name, phone and notes never go to logs.
    7. The app treats `204` and `404 NOT_FOUND` as success and clears the appointment cache on the phone. A `404` without the code `NOT_FOUND` is an error (PO decision, security review pending).

### 6.12 Free slot calculation (online booking)

Constants (R1, not configurable unless stated) (D-41):

| Name | Value |
|---|---|
| `SLOT_STEP` | 15 min |
| `MIN_LEAD_TIME` | 60 min |
| `BOOKING_HORIZON` | local dates from today to today + 30 days inclusive |
| `bufferMinutes` | master setting ∈ {0, 5, 10, 15, 20, 30}, default 0 |

Algorithm for service `s` (duration `d`) and local date `D` in master timezone `Asia/Baku`:

1. If `D` is outside the horizon → no slots.
2. If `D` is inside any day-off range of the master → no slots.
3. If `D` has a special day → its working period minus its breaks (FB-10). Else, if weekday(`D`) is non-working → no slots; otherwise the working period of the weekday minus its breaks. These are the **effective working intervals** of `D` (§6.9).
4. Take **blocking appointments**: all master appointments with `status ≠ cancelled` that intersect day `D` (any source, inside or outside working hours).
5. For each effective interval `[S, E)`: candidates `t = S, S+15, S+30, …` while `t + d ≤ E` (service must fit fully inside one interval — it never spans a break; buffer does not need to fit before `E` or before a break).
6. Candidate `t` is free iff `t ≥ now + MIN_LEAD_TIME` and for every blocking appointment `A`: **not** (`t < A.endsAt + b` and `A.startsAt < t + d + b`), where `b = bufferMinutes`. Breaks are not appointments: the buffer is not applied around breaks.
7. Result: sorted unique list of free `t`.

Booking creation repeats steps 1–6 for the requested `startsAt` **inside a transaction holding a per-business lock** (`SELECT … FROM businesses WHERE id = ? FOR UPDATE`). If `startsAt` is not one of the computed free candidates → `409 SLOT_UNAVAILABLE`.

Example 1: hours 10:00–14:00, no breaks, service 60 min, existing appointment 11:00–12:00, now far in the past. With buffer 15: free = `12:15, 12:30, 12:45, 13:00`. With buffer 0: free = `10:00, 12:00, 12:15, 12:30, 12:45, 13:00`.
Example 2: hours 10:00–18:00, break 13:00–14:00, service 60 min, no appointments: free = `10:00 … 12:00` (step 15, 9 slots) and `14:00 … 17:00` (13 slots); `12:15` is not offered because it would overlap the break. More test vectors are in BOOKING-01.

### 6.13 Public booking — validation, limits, anti-spam (D-48)

Request fields: `serviceId`, `startsAt`, `clientName`, `clientPhone`, `consentAccepted`, `locale`, `website` (honeypot), `captchaToken` (when required). Headers: `Idempotency-Key` (UUID, required), `X-Device-Id` (UUID, required; generated by the web page, kept in `localStorage` key `sheasy_device_id`).

1. `clientName`: required (missing or `null` → `400 VALIDATION_ERROR {field: clientName, code: required}`); the client-name rule §6.11 rule 9b (NFC, any visible characters, 2–60: at least 2 visible characters, at most 60 code points), then the public-booking rule §6.11 rule 9c (`://`, `www.`, `@` or a phone number of 7 or more digits → `code: format`).
2. `clientPhone`: §6.1 rule 3 (mobile prefixes).
3. `consentAccepted` must be `true` (`400 CONSENT_REQUIRED`); backend stores consent time, `privacyPolicyVersion` (config `PRIVACY_POLICY_VERSION`) and the page `locale` (which language version of the text was shown). One version id covers the AZ, RU and EN texts of the policy. The page has no checkbox (D-382, FB-21): under the button stands one line `web_consent` (§9) with a link to the Privacy Policy, and tapping «Qeydiyyatı təsdiqlə» is the consent. Every request of the page, a retry too, carries `consentAccepted: true` and the `locale` in which the line was shown at the tap. That data goes to the master, that the operator is Sheasy and that data is stored on servers in the EU is stated in the Privacy Policy itself (its final text: Q-56).
4. Honeypot `website` non-empty → `422 BOOKING_REJECTED`, nothing created, event counted in metrics.
5. Idempotency: same `Idempotency-Key` + same body within 24 h → same `201` response, no second appointment, no captcha re-check; same key + different body → `409 IDEMPOTENCY_CONFLICT`.
6. Limits (D-48):

   | # | Limit | Value | Counted |
   |---|---|---|---|
   | L1 | Active future online bookings per client phone (hash) per master | 2 | successful bookings, `status = scheduled`, `startsAt > now` |
   | L2 | Online bookings per client phone (hash), all masters, rolling 24 h | 5 | successful bookings |
   | L3 | Online bookings per `X-Device-Id` (hash), all masters, rolling 24 h | 5 | successful bookings |
   | L4 | Booking POSTs per IP | **30** / 60 min and **100** / 24 h | every submission that reaches the booking service, failed ones included; an idempotent replay and a request with a wrong format are not counted. A submission refused by the hourly limit does not spend the daily one |
   | L5 | Online bookings per master, rolling 24 h | **20** | successful bookings; reaching it raises a `WARN` event `booking_master_daily_limit` (master id only) routed to the team alert channel |
   | L6 | Public GET (profile, slots) per IP | 120 / min | all requests (SSR requests with a valid internal key are counted separately, rule 11) |
   | L7 | Online bookings per (IP hash, master), rolling 24 h | **8** | successful bookings |

   The values are defaults (L4 and L7 raised 23.12.2026, TECH-137; were 10 / 30 and 3). L1–L5 and L7 are backend settings (seven variables, `specs/tasks/R1/TECH-137-booking-limits-config.md`): each is an integer ≥ 1 and L7 is lower than L5, otherwise the application does not start. L7 = 10 and L4 = 60 / 300 are allowed only while the captcha is on (rule 9, TECH-63); when it is switched off, they are set back to the defaults by hand.

7. **One public answer for any booking limit**: L1, L2, L3, L4, L5, L7 and the future appointments cap (§6.10 rule 13) on `POST …/bookings` → `429 BOOKING_LIMIT_REACHED`, **no `details`**, `Retry-After: 3600` (constant, so the header does not reveal the limit type), one generic text `web_limit_generic`. The limit type goes only to logs and metric `booking_limit_total{limit=L1…L7}`. L6 on GET → `429 RATE_LIMITED` with real `Retry-After`.
8. The client phone used for limits is stored only as `client_phone_hash` = HMAC-SHA256(`HMAC_SECRET`, E.164 phone), 64 hex chars; the raw phone is stored only in the master's `clients` row. IP and device id are stored only as HMAC-SHA256 hashes (`ip_hash`, `device_hash`), nulled after 90 days.
9. **CAPTCHA (Cloudflare Turnstile) is built in and off by default**: backend flag `BOOKING_CAPTCHA_ENABLED` (default `false`). When `true`: `PublicMaster.captchaRequired = true`, the web page renders the Turnstile widget, and `POST …/bookings` requires `captchaToken`; missing, invalid, expired or unverifiable (siteverify error or timeout 3 s) → `400 CAPTCHA_INVALID` (fail closed — accepted by Leyla, Q-60 b). When `false`: `captchaToken` is ignored. Switching the flag needs no release (env change + restart); pages already open get `400 CAPTCHA_INVALID`, re-fetch the profile and show the widget.
10. Errors on the public API never reveal other clients' data, whether a phone exists in the master's book, or which limit was hit.
11. **Server-side web requests**: the Next.js server calls `GET /v1/public/masters/{slug}` with header `X-Internal-Key` = secret `WEB_INTERNAL_KEY` (≥ 32 random bytes). A matching key (constant-time compare) puts the request into a separate bucket of **600 / min** (whole web server, not per IP) instead of L6. A missing or wrong key → normal per-IP L6 (no error). The key exists only in server-side env (never `NEXT_PUBLIC_*`, never in the browser bundle) and is never logged. `X-Internal-Key` is not in the CORS allowed headers.
12. Client IP for all IP-based limits is derived per §8 rule 7 (trusted proxy).
13. No client self-cancel / reschedule endpoint or link (D-44); the confirmation shows the master's phone.

### 6.14 Push (D-32, D-48)

1. Only event in R1: `booking.created` (online booking created) → all registered devices of the master. No push for actions made by the master, no push about schedule conflicts.
2. Text in master `locale`; client name (≤ 30 chars) and service name only; no phone, no notes, no price in payload.
3. Android: `android.notification.visibility = PRIVATE`, channel `bookings` with lock-screen visibility private — on a secure lock screen the content is hidden until unlock. iOS: no change (system "Show Previews: When Unlocked" by default).
4. Delivery asynchronous after DB commit; FCM `ttl` 24 h, priority high; 3 retries with backoff 2 s / 10 s / 60 s on 5xx/timeouts; token removed on `UNREGISTERED` / `INVALID_ARGUMENT`. Booking success does not depend on push.
5. Full matrix: `specs/push-matrix.md`.

### 6.15 Account deletion (D-46)

1. Confirmation by a code to the account email: `POST /v1/me/deletion-code {locale}` → `202` challenge (purpose `account_deletion`, TTL 600 s; limits of §6.2 rules 4–7 plus **5** requests per user per rolling 24 h → `429 OTP_SEND_LIMIT`), then `DELETE /v1/me {challengeId, code}` → `204`. Wrong / expired code and attempts exactly as §6.2 rule 8 (`400 OTP_INVALID`, `400 OTP_EXPIRED`, `429 OTP_ATTEMPTS_EXCEEDED`). The challenge must belong to the caller (other user's challenge → `400 OTP_EXPIRED`). One confirmation in the UI (warning + code + button), no second dialog.
1a. **Alternative confirmation by Apple (F-07)** for a caller with a linked Apple identity: `DELETE /v1/me {appleIdentityToken, authorizationCode, rawNonce}`. The token is verified exactly as §6.3 rule 3; failure, nonce mismatch, `sub` ≠ the caller's Apple identity, or no Apple identity → `400 REAUTH_FAILED`, nothing deleted; Apple JWKS unavailable → `503 PROVIDER_UNAVAILABLE`; counts in the `SOCIAL_IP_15MIN` bucket. The fresh `authorizationCode` is exchanged (§6.3 rule 4) and the token from that exchange is revoked in rule 2; if the exchange fails, the stored token (if any) is revoked instead. Both variants in one request, or neither → `400 VALIDATION_ERROR`. On iOS the app offers this variant first to users with an Apple identity; it also solves the relay address with forwarding turned off. On Android only the code is offered.
1b. **Lock after a change of email (SUP-T8, support runbook §8):** while the last confirmed change of the account email (§6.20, `email_change_log`) is less than **7 days** old, `POST /v1/me/deletion-code` and `DELETE /v1/me` (both variants) answer `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE` with `details.lockedUntil` = last `changed_at` + 7 days (UTC). Checked before anything else of the request except the rate limits (user daily limit of rule 1, `SOCIAL_IP_15MIN` of rule 1a): no code is sent, the challenge of a `DELETE` is not consumed, nothing is deleted. Reason: a thief who took the mailbox changes the email and then deletes the account irreversibly before support can react. Logged `INFO deletion_locked reason=recent_email_change` with the user id only. Mobile text for the code: follow-up task (until then the generic error).
2. Before deleting: for each Apple identity with a stored token → `POST https://appleid.apple.com/auth/revoke` (`token`, `token_type_hint=refresh_token`, `client_id = APPLE_BUNDLE_ID`, client secret as §6.3 rule 4), timeout 5 s, 1 retry after 1 s. Failure or missing token does not block deletion; logged as `WARN apple_revoke_failed` (no token values) and counted in `apple_revoke_total{result}` (`revoked | no_token | failed`) with the alert of §6.3 rule 4.
3. Then in one transaction: delete the business(es) where the user is `owner` (R1: exactly one) — cascades remove `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `business_members`, `business_entitlements`, `domain_events`; `business_slugs.business_id` set to `NULL` (slugs stay reserved forever) — then delete the user (cascades `auth_identities`, `devices`, remaining memberships).
4. After commit: delete `rt:user:{userId}` (all refresh families become invalid; the `rt:{hash}` entries expire by their TTL) and the limit keys keyed by the user id (`otp:user:account_deletion:`, `otp:user:email_change:`, `logoutall:user:`); 3 retries after 100 ms, 500 ms, 2 s; if Redis still fails, the answer is still `204` (the user row is gone, so every token is already rejected) and `ERROR account_deletion_redis_cleanup_failed` is logged (PROFILE-04 rule 5). No grace period, no restore, no export.
5. The same email (and the same Google / Apple account) can create a new account right after deletion; the new account gets a new random slug.
6. Data remains only in encrypted database backups for ≤ 30 days (§8 rule 10); this period is stated in the Privacy Policy (D-46).
7. Mobile deletes local encrypted caches and the cache key (§8 rule 9).
8. Edge: a master with an Apple relay email who turned off forwarding cannot receive the code; on iOS they confirm with Apple (rule 1a); otherwise they write to support (address in the Privacy Policy), and support deletes manually within 30 days following the support runbook with identity check (§8.2, F-09): only on a request sent **from the account address** or confirmed in the app; every support action is logged (Q-68 h closed with this change).

### 6.16 Master acceptance of Terms and Privacy Policy (D-48)

1. Documents: Terms of Use and Privacy Policy. The app shows them on its own screen from texts bundled in the app (FB-02, D-104); the same texts are published at `https://{WEB_DOMAIN}/{locale}/legal/terms` and `/{locale}/legal/privacy` before public release for the stores and the booking page (Q-56, REL-01). Versions are backend config `TERMS_VERSION` and `PRIVACY_POLICY_VERSION`, format `YYYY-MM-DD`, one version id per document for all three languages.
2. The sign-in screen loads `GET /v1/public/legal` and shows «Davam etməklə İstifadə şərtləri və Məxfilik siyasəti ilə razılaşırsınız» under the sign-in buttons, with links (in-app browser). If the versions cannot be loaded, the sign-in buttons are disabled and the screen shows `err_network` with «Yenidən cəhd et».
3. Every sign-in request (`/auth/email/verify`, `/auth/google`, `/auth/apple`) carries `acceptedTermsVersion` and `acceptedPrivacyPolicyVersion`. They are checked **only when the request creates an account**: they must equal the current config values, else `400 LEGAL_VERSION_MISMATCH` with `details.termsVersion`, `details.privacyPolicyVersion` (current); mobile always sends the versions bundled with its texts and on mismatch shows `err_legal_version` («update the app», FB-02 rules 10–12); after the update the master repeats (for email, the same challenge and code stay valid within TTL). For existing users they are ignored.
4. Stored on `users` at creation: `terms_accepted_at`, `terms_version`, `privacy_policy_version`. Never changed in R1 (re-acceptance flow is out of scope).

### 6.17 «Zəng et» and «Mesaj» (WhatsApp) for a client (D-57, D-60)

1. Where: (a) every appointment card on Home and in the Calendar (week and month day list); (b) the appointment detail sheet. Not on the client detail screen in R1 (it keeps «Zəng et» only).
2. Shown only when the appointment's client has `phoneNumber`; otherwise neither button is rendered (no disabled state).
3. «Zəng et» opens `tel:+994XXXXXXXXX`. «Mesaj» opens `https://wa.me/994XXXXXXXXX` (digits without `+`) — with `?text=<URL-encoded reminder>` when the appointment `status = scheduled`; without `text` for `completed`, `no_show`, `cancelled` ⚠️ Assumption (Nigar, Q-69).
4. The link is opened with the system handler (external application): the WhatsApp app if installed, otherwise the browser (`wa.me` page). No WhatsApp API, no server call, nothing is sent by Sheasy; the master edits the text in WhatsApp and sends it.
5. Reminder text (key `wa_reminder`, language = the app language of the master ⚠️ Q-69): placeholders `{clientName}` (client name as in the book), `{serviceName}`, `{date}` (localized `d MMMM, EEEE`, e.g. 2026-12-05: AZ «5 dekabr, şənbə», RU «5 декабря, суббота», EN «5 December, Saturday»), `{time}` (`HH:mm`, Asia/Baku), `{masterName}` (`displayName`). When `displayName` is null the template `wa_reminder_no_name` (without the signature) is used. Text in §9.
6. Touch targets ≥ 44 × 44 pt; the buttons stop tap propagation, so a tap on them does not open the detail; a tap anywhere else on the card opens the detail (D-50). Layout and icons: Aleksandra's updated card prototype (dependency).
7. A landline client phone is not filtered: WhatsApp itself shows that the number is not on WhatsApp.
8. Future (not R1): automated reminders N hours before an appointment through the WhatsApp Business Platform (D-61, pending decision on cost and Meta verification). The R1 model already has what they need (`appointments.starts_at`, `status`, `clients.phone_number`); delivery state will live in a separate table (`data-models.md` §15). Nothing in R1 depends on it.

### 6.18 Business workspace, memberships, entitlements (D-59)

1. All business data (services, schedule, days off, clients, appointments, online bookings, slugs, entitlements, events) belongs to a **business**, never to a user. A user reaches a business through `business_members` with a role `owner | admin | staff`.
2. **Account creation** (any sign-in method) in one transaction: `users` (`locale` from the request, `status='active'`, legal fields) → `businesses` (`timezone='Asia/Baku'`, `booking_enabled=true`, `buffer_minutes=0`, `sectors='{}'`, `display_name=NULL`, `contact_phone=NULL`, `subscription_tier='free'`, slug `usta-` + 6 chars `[a-z0-9]` unique in `business_slugs` with `source='random'`) → `business_members` (`role='owner'`) → events `account.created` and `user.signed_in`.
3. R1 invariant: every user has exactly one membership, role `owner`; every business has exactly one owner. No R1 endpoint creates `admin` / `staff` members or a second business.
4. **`BusinessContext`** (service layer): every authenticated request resolves `businessId` from the caller's single membership; repositories and services take `businessId`, never `userId`, for business data. A future salon level adds a business selector (e.g. header) and role checks without changing the tables. Authorization rule in R1: `owner` may do everything that the R1 API offers.
5. Push recipients for a business event (`booking.created`): devices of all members with role `owner`.
6. **Entitlements**: `EntitlementService.isEnabled(businessId, Feature)` / `limit(businessId, Feature)` read `business_entitlements` (row valid while `valid_from ≤ now < valid_until`) or fall back to `Feature.defaultEnabled`. R1 has no gated feature: the table is empty and no endpoint calls the service (D-45). Future paid add-ons and salon seats (`seats`) are granted as rows, not as `if (tier == pro)` in code.

### 6.19 Domain events for future analytics (D-59)

1. `DomainEventPublisher.publish(businessId, actorUserId?, eventType, entityId?, properties)` inserts into `domain_events` in the **same transaction** as the change.
2. Catalog, properties and emitting tasks: `data-models.md` §13 (10 event types). Properties never contain names, phones, emails, notes, labels, IPs or tokens; a unit test per event type checks the allowed keys.
3. No consumer, export, API or retention job in R1; rows are deleted with the account (D-46) ⚠️ Assumption (Nigar, Q-70).

### 6.20 Change of account email (D-56, F-01)

The email is the key to the account (sign-in codes, deletion). A session alone (an unlocked or stolen phone, a stolen refresh token) must not be enough to replace it, so the change is confirmed by **both** addresses and ends all other sessions.

1. **Step 1** `POST /v1/me/email/change {newEmail, locale}`: normalization §6.2 rule 1; equal to the current email → `400 VALIDATION_ERROR` (`details.fields[0] = {field: newEmail, code: same_as_current}`); used by another user → `409 EMAIL_TAKEN` (no email sent); otherwise a code (purpose `email_change_current`, TTL 600 s) is sent to the **current** `users.email` with `email_change_current_*` (§9) → `202 OtpChallengeResponse`. The challenge keeps `userId`, `newEmail`, `locale`. Limits §6.2 rules 4–7 (per-address limits on the current address) plus `OTP_USER_DAILY` (**5**) step-1 requests per user per rolling 24 h → `429 OTP_SEND_LIMIT`. Repeating step 1 after the 60 s cooldown is the resend of the step-1 code.
2. **Step 2** `POST /v1/me/email/verify-current {challengeId, code}`: only an `email_change_current` challenge of the caller (else `400 OTP_EXPIRED`). First, without touching the challenge: `newEmail` taken by another user → `409 EMAIL_TAKEN`; any send limit for the new address (§6.2 rules 4–7) → its `429`. Then verification as §6.2 rule 8 (atomic). Correct code → challenge deleted → new challenge (purpose `email_change_new`, TTL 600 s, same `userId`, `newEmail`, `locale`) → code to `newEmail` with `email_change_*` → `202` with the new `challengeId`. Provider failure → `503 EMAIL_SEND_FAILED` and the step-1 challenge is restored (same id, code, attempts, remaining TTL).
3. **Resend in step 3** `POST /v1/me/email/resend-new {challengeId}`: only a live `email_change_new` challenge of the caller (else `400 OTP_EXPIRED`) → replaced by a new `email_change_new` challenge (new id, new code, attempts 0, TTL 600 s) → code to `newEmail` → `202`; cooldown and limits §6.2 rules 4–7 on the new address.
4. **Step 3** `POST /v1/me/email/confirm {challengeId, code, refreshToken, deviceId?}`: only an `email_change_new` challenge of the caller (else `400 OTP_EXPIRED`). `refreshToken` must be an active refresh token of the caller (not rotated, not superseded), else `401 INVALID_REFRESH_TOKEN` — checked before the code, the challenge stays untouched. Then verification as §6.2 rule 8. Success, in one transaction → `users.email = newEmail`, `email_verified_at = now()`, `email_is_private_relay` recomputed, `tokens_valid_after = now()`, all `devices` of the user except `deviceId` (if it is the caller's) deleted; a row in `email_change_log` (`changed_at = now()`, HMAC of the old and of the new address, `data-models.md` §11a; SUP-T7) is written in the same transaction; unique violation → `409 EMAIL_TAKEN`, nothing changed. After commit, in this order: (a) the notice of rule 5 is sent; (b) **every** refresh family of the user is revoked, including the caller's (`rt:user:{userId}` deleted, D-84); (c) a new token pair is issued in a **new** family, started after `tokens_valid_after`, so it passes §6.4 rule 5a → `200 {me: MeResponse, tokens: AuthTokensResponse}`. The caller's family is not rotated: it started before `tokens_valid_after = now()` and §6.4 rule 5a would reject it. Steps (b) and (c) are each retried 3 times (100 ms, 500 ms, 2 s); if one still fails → `500 INTERNAL_ERROR`, `ERROR email_change_revoke_failed` (user id only); the email change stays, every old access and refresh token is already rejected (§6.4 rules 2 and 5a), and the master signs in again with the new email. Mobile stores the new tokens at once (the access token and refresh token used for the call no longer work).
5. A notice (`email_changed_*`, §9) is sent to the **old** address with the new address masked and `{supportEmail}`; send failure of the notice does not fail the change. Logged `INFO email_changed` with the user id only.
6. Linked Google / Apple identities stay linked (they are found by `sub`, not by email). (Q-68 g closed with this change.)
7. No access to the current address → no in-app change; the master writes to support (hint `email_change_no_access`, §9); support follows the runbook with identity check (§8.2, F-09).
8. **Uncertain result of step 3 in the app (TECH-68, D-187, D-190, D-193).** The change is one transaction, and after it the server answers only `200` or `500` (rule 4), so a `4xx` with an error code means nothing changed. When step 3 was sent and ended with no answer (no connection, a timeout), a status ≥ 500, an answer without a known error code, or a failure in the app after the answer, the result is unknown: the change may have happened. The app then shows, under the usual error, the persistent hint `email_change_maybe_done` (§9). It stays on the email-change screen until the screen is closed or a confirmation succeeds, and the screen reader announces it. Until the end of the app session the app also remembers the uncertain result, in memory only (D-193): the sign-in leaves the email field empty, shows the same hint and never pre-fills the new address, because a sign-in with an address that did not change would create a new empty account. The mark clears on a successful sign-in, a successful change and an app restart. A clear refusal (`OTP_INVALID`, `OTP_EXPIRED`, `EMAIL_TAKEN`, `OTP_ATTEMPTS_EXCEEDED` or any other `4xx` with a code) shows no hint. The server and the contract do not change. Mobile rules: UI-30; criteria: `specs/tasks/R1/TECH-69-batch5-tails.md`.

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  participant API as Backend
  participant OLD as Current mailbox
  participant NEW as New mailbox
  M->>API: POST /v1/me/email/change {newEmail, locale}
  API->>OLD: code (email_change_current)
  API-->>M: 202 {challengeId: c1}
  M->>API: POST /v1/me/email/verify-current {challengeId: c1, code}
  API->>NEW: code (email_change_new)
  API-->>M: 202 {challengeId: c2}
  M->>API: POST /v1/me/email/confirm {challengeId: c2, code, refreshToken, deviceId}
  API->>API: one transaction: email = newEmail, tokens_valid_after = now(), delete other devices
  API->>OLD: notice (email_changed, new address masked)
  API->>API: revoke ALL refresh families incl. the caller's (D-84), retried 100/500/2000 ms
  API->>API: issue a new token pair in a new family, retried 100/500/2000 ms
  API-->>M: 200 {me, tokens (new family)}
```

## 7. Edge cases

| # | Case | Expected behaviour |
|---|---|---|
| E1 | Time zone | All timestamps stored as `timestamptz` (UTC). Server computes days, working hours, breaks, days off and slots in `Asia/Baku` (UTC+4, no DST). API responses use UTC `Z`; slots also return `localTime` (`HH:mm`) and `date`. Web and mobile render in Asia/Baku regardless of device time zone; web shows «Bakı vaxtı ilə» if device tz differs. |
| E2 | Day boundary | Local date `D` = `[D 00:00, D+1 00:00)` Asia/Baku = `[D-1 20:00Z, D 20:00Z)`. Calendar `from/to` and day-off dates are local dates. |
| E3 | Two clients take the same slot | Per-master lock: first gets `201`, second `409 SLOT_UNAVAILABLE`; web refetches slots. |
| E4 | Lead time passes while client fills the form | `409 SLOT_UNAVAILABLE`. |
| E5 | Double tap / network retry on booking | Same `Idempotency-Key` → same `201`, one appointment, one push. |
| E6 | Master cancels an online booking | Slot frees immediately; client not notified (D-32); app shows hint + «Zəng et». |
| E7 | Master edits time of an online booking | Allowed (agreed by phone); overlap rules as manual; client not notified. |
| E8 | Master changes working hours, breaks, or buffer after bookings exist | Existing appointments untouched; only future slots change; mobile shows the conflicts list (§6.9.3). |
| E9 | Service edited, deactivated or deleted after booking | Appointment snapshot unchanged; booking with an inactive/deleted service → `404 SERVICE_NOT_FOUND`. |
| E10 | Master switches booking off between page load and submit | `409 BOOKING_UNAVAILABLE`; page shows «Usta hazırda online qeyd qəbul etmir». |
| E11 | Slug changed after link was shared | Old link redirects (308) to new slug. |
| E12 | Account deleted | Public page and API: `404 MASTER_NOT_FOUND`; web page «Səhifə tapılmadı» at the next page load (no page cache, §6.6 rule 10). A client who already has the page open gets «Usta hazırda online qeyd qəbul etmir» on the time step or on submit (W1, TECH-64 W-8). |
| E12a | Page blocked by support (§6.6 rule 11) | Same as E12 for the public page and API; the master's app is unchanged. |
| E13 | Online client phone already in master's book with another name | Client name kept; appointment `bookedName` = entered name; app shows «Online adı: …» in detail. |
| E14 | Client books with the master's contact phone (testing) | Allowed; counts in limits. |
| E15 | Manual appointment crossing midnight | Allowed; shown on the start date only in calendar. Online slots never cross midnight (periods end ≤ 23:45). |
| E16 | No push permission / no devices / FCM down | Booking succeeds; master sees it in the calendar on next refresh (pull-to-refresh and on app resume). |
| E17 | Master logged in on 2 devices | Both receive push; logout on one removes only its device token. |
| E18 | Refresh token expired (30 days idle) | `401 INVALID_REFRESH_TOKEN` → mobile clears tokens and encrypted caches and opens the sign-in screen; «E-poçt ilə davam et» has the last email pre-filled. |
| E19 | Sign-in interrupted after the code was sent | Challenge expires after 10 min; the master requests a new code (after the 60 s cooldown). |
| E20 | Onboarding interrupted | On next start, if `onboardingCompletedAt = null`, onboarding resumes at Sector step. |
| E21 | Slots requested for past date or > horizon | `400 VALIDATION_ERROR` for past `from`; dates beyond horizon return empty `slots`. |
| E22 | Master has manual appointment outside working hours, in a break, or on a day off | Still blocks overlapping online slots (§6.12 step 4); appears in schedule conflicts. |
| E23 | Status change to completed for a future appointment | `409 INVALID_STATUS_TRANSITION`. |
| E24 | Master adds many services | Allowed without limit (D-45). |
| E25 | Concurrent schedule update and booking | Booking transaction reads working hours, breaks and days off under the same per-business lock; `PUT /working-hours` and day-off writes also take the lock; the booking either sees the old schedule completely or the new one. |
| E26 | Day off created on dates with existing appointments | Day off saved (`201`); appointments stay `scheduled`; conflicts list shows them with `reason=day_off`; no message to clients. |
| E27 | Day off created for today | Allowed; today's remaining slots disappear immediately (slots are `no-store`). |
| E28 | Client loaded slots, master adds a day off, client submits | `409 SLOT_UNAVAILABLE` (re-check under lock). |
| E29 | Vacation covers the whole 30-day horizon | Page loads normally (`bookingAvailable=true`); all dates disabled; web shows «Yaxın 30 gündə boş vaxt yoxdur»; reason not shown. |
| E30 | Master deletes an ongoing vacation | Allowed (`204`); slots from today reappear by the weekly schedule. |
| E31 | Overlapping day-off ranges | `409 DAY_OFF_OVERLAP`; adjacent ranges allowed. |
| E32 | Break makes a long service impossible | E.g. hours 10:00–18:00, break 13:00–14:00, service 300 min: before break 3 h, after break 4 h → no slots that day; the page shows the date disabled. |
| E33 | Turnstile switched on during an attack while pages are open | Submit → `400 CAPTCHA_INVALID`; web re-fetches profile (`captchaRequired=true`), shows widget, keeps form data. |
| E34 | Any booking limit hit | Same `429 BOOKING_LIMIT_REACHED` body and `Retry-After: 3600` for every limit; text `web_limit_generic`. |
| E35 | Email typed with capitals or spaces (` Aynur@Gmail.com `) | Normalized to `aynur@gmail.com` → the same account. |
| E36 | Refresh retried after a network drop within 30 s | New pair issued, sessions not revoked (§6.4 rule 4). |
| E37 | Master signed up by email, later uses Google with the same email | Trusted address (Gmail, Workspace `hd`): Google identity linked automatically; same account and data. Other domains: `409 EMAIL_SIGN_IN_REQUIRED`, the master signs in by email code (§6.3 rule 5.2). |
| E38 | Master signed up with Apple «Hide My Email», later uses Google (real email) | Two different accounts (different emails). Avoided by changing the Apple account email to the real one (§6.20; the relay must forward the step-1 code); no data merge in R1. |
| E39 | Global email cap reached | `429 RATE_LIMITED` on email codes until local midnight; Google and Apple sign-in keep working; `ERROR email_daily_cap` alert. |
| E40 | Email provider down | `503 EMAIL_SEND_FAILED`; mobile shows `err_email_send_failed`; Google / Apple still work. |
| E41 | Master deletes the account and signs in again with the same email or Google | A new empty account (new random slug); old slugs stay reserved. |
| E42 | Client has no phone | No «Zəng et» / «Mesaj» on the card and in the detail. |
| E43 | WhatsApp not installed | `wa.me` opens in the browser (WhatsApp web page with «Continue to chat» / download). |
| E44 | Contact phone cleared after the link was shared | Readiness `missing=["contact_phone"]` → public page «Usta hazırda online qeyd qəbul etmir»; existing bookings untouched. |
| E45 | Phone stolen while signed in | The master signs in on another phone (email code / Google / Apple) and taps «Bütün cihazlardan çıx» → the thief's refresh token → `401`, access token dies at once (`tokens_valid_after`), push stops (§6.4 rule 8). The thief cannot change the email without the code from the current mailbox (§6.20). |
| E46 | Someone with the master's unlocked phone starts an email change | Step 1 sends the code to the master's current mailbox with the text «if this was not you, do not share the code» (§9); without that code nothing changes. |
| E47 | 20 parallel wrong verifies on one challenge (scripted attack) | At most 3 are evaluated; the rest → `429 OTP_ATTEMPTS_EXCEEDED`; the address is locked 600 s (§6.2 rule 8). |
| E48 | Refresh retried inside 30 s and both responses reached different clients (token stolen) | The pair replaced inside the grace is `superseded`; whoever presents it later triggers reuse → all sessions revoked (§6.4 rule 4). |
| E49 | Apple user with relay forwarding off deletes the account on iOS | Confirms with Apple (§6.15 rule 1a); no email needed. On Android: support (§6.15 rule 8). |

## 8. Non-functional and security requirements (D-48, `docs/SECURITY.md`)

1. API p95 latency ≤ 300 ms for reads, ≤ 500 ms for booking POST at 10 rps (R1 load target).
2. Public profile, slots and booking responses: `Cache-Control: no-store` (profile since TECH-65; a cached copy would outlive a deleted or blocked page or a hidden address); schedule conflicts: `no-store`.
3. CORS for public endpoints: `https://{WEB_DOMAIN}` (prod `https://sheasy.az`), the staging web host, `http://localhost:3000` (dev only). Allowed headers: `Content-Type, Idempotency-Key, X-Device-Id`. Authenticated endpoints: no CORS (mobile only).
4. All errors use `ErrorResponse` `{code, message, details?, traceId}`; no stack traces.
5. All IDs are UUIDv4.
6. Logging: never sign-in codes, any tokens (access, refresh, Google ID token, Apple identity token, Apple authorization code and refresh token, FCM, captcha), unmasked emails (only `a***@gmail.com`), `X-Internal-Key`, `X-Device-Id`, `Idempotency-Key` values, notes, client names, raw IPs (only `ipHash`), query string of `/v1/clients`; phones only masked (§6.1 rule 5). Sentry: `sendDefaultPii=false`, scrubbing of the same fields, EU region if the plan allows (checked at account creation, D-39).
7. **Client IP behind proxies**: `TRUSTED_PROXY_HOPS` is required configuration in every environment (no default in `prod`/`stg` profiles; the app fails to start without it). The client IP is the entry of `X-Forwarded-For` at position (number of entries − `TRUSTED_PROXY_HOPS`). If Cloudflare proxy is in front, `CF-Connecting-IP` is used only when the request comes from a configured Cloudflare IP range. A test on each environment proves that a request with a spoofed `X-Forwarded-For: 1.2.3.4` is not attributed to `1.2.3.4` (R1-06).
8. HTTP headers — API: `Strict-Transport-Security: max-age=31536000; includeSubDomains`, `X-Content-Type-Options: nosniff`, `Cache-Control: no-store` on all authenticated responses. Web: CSP with nonces (no `unsafe-inline` for scripts; `script-src`/`frame-src` allow `https://challenges.cloudflare.com` for Turnstile), `frame-ancestors 'none'`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Content-Type-Options: nosniff`, HSTS; no third-party scripts or analytics collecting name or phone (Turnstile script is loaded only when `captchaRequired=true`).
9. **Data on the phone**: Hive boxes with client or appointment data are encrypted (`HiveAesCipher`, 256-bit key in `flutter_secure_storage`), deleted together with the key on logout, session expiry (`INVALID_REFRESH_TOKEN`) and account deletion. Android: `android:allowBackup="false"` and data-extraction rules excluding all app data from cloud backup and device transfer. iOS: default data-protection class `NSFileProtectionCompleteUntilFirstUserAuthentication` and Keychain items with `KeychainAccessibility.first_unlock_this_device` (accepted by Leyla, Q-60 e, F-10). Mock adapters and fake sign-in tokens exist only in debug builds (`kDebugMode`); the release build contains no mock adapter code (CI check, F-11). Network logging only in debug builds; release builds have no `debugPrint` output and no Dio logging interceptor.
10. **Backups** (R1-06, Qabil): external database dumps are encrypted before upload (`age` or `gpg`; private key only in the secret store / password manager, never in the repo), never stored as CI artifacts and never printed to logs, stored in the EU, deleted automatically after ≤ 30 days. Provider PITR (3 days) is accepted. Redis has no persistent dumps outside the provider.
11. Idempotency records (`idem:booking:*`, 24 h) contain the client name and the master phone; their values are never logged.

### 8.1 Checklist for R1-06 (Qabil) — required before the first public deploy

- [ ] `TRUSTED_PROXY_HOPS` set per environment; spoofed `X-Forwarded-For` test green on staging and production.
- [ ] Email provider chosen and configured (`EMAIL_PROVIDER`, `EMAIL_PROVIDER_API_KEY`, `EMAIL_FROM=Sheasy <no-reply@sheasy.az>`); SPF, DKIM and DMARC (`p=quarantine` at least) for `sheasy.az` pass; provider daily quota ≥ `EMAIL_DAILY_CAP` (500); no click / open tracking; DPA available; region recorded for the Privacy Policy.
- [ ] `email_daily_cap` and `booking_master_daily_limit` events delivered to the team alert channel.
- [ ] Alerts on `apple_token_exchange_total{result="failed"}` and `apple_revoke_total{result="failed"}` (> 5 % over 60 min with ≥ 20 events) and a dashboard of `auth_rate_limited_total{reason}` delivered to the team alert channel (F-04, F-08).
- [ ] **Runbook «raise `EMAIL_DAILY_CAP` without deploy»** (F-04) in `docs/ops/` (path chosen by Qabil): who may do it (Qabil, Nigar), how (`SET cfg:email_daily_cap <n>` in the production Redis through the provider console or a one-off admin command — never through a code change), the upper bound (provider plan daily quota), how to return to the config value (`DEL cfg:email_daily_cap`), and that the change is written to the ops log; tested once on staging (cap 4 → 10 takes effect within 60 s without restart).
- [ ] Apple: Sign in with Apple capability on the bundle id; `APPLE_BUNDLE_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (Sign in with Apple key, `.p8`), `APPLE_TOKEN_ENC_KEY` (32 random bytes, base64) in secrets; `sheasy.az` + `no-reply@sheasy.az` registered in Apple Developer → Sign in with Apple for Email Communication (relay delivery test green) — **blocker for App Store review** (F-14): without it a reviewer with «Hide My Email» gets no code.
- [ ] Google: OAuth clients (iOS, Android with SHA-1 of the debug, upload and **Play App Signing** keys, server/web) in one Google Cloud project; `GOOGLE_CLIENT_IDS` = iOS client id + server client id; `GOOGLE_AZP_CLIENT_IDS` = iOS client id + every Android client id (F-13); OAuth consent screen published (app name Sheasy, privacy policy URL).
- [ ] `WEB_INTERNAL_KEY` generated (≥ 32 random bytes), stored in backend and web server-side secrets; absent from the browser bundle.
- [ ] `BOOKING_CAPTCHA_ENABLED=false`, `TURNSTILE_SECRET_KEY` and `NEXT_PUBLIC_TURNSTILE_SITE_KEY` configured (Cloudflare account — Tural, D-39); a staging run with the flag `true` passes the booking happy path.
- [ ] Backups encrypted, EU, ≤ 30 days retention, not in CI artifacts or logs.
- [ ] Whether the hosting platform's HTTP logs record query strings is checked; if yes, reported to Nigar (then `/v1/clients` search moves to a request body).
- [ ] `ALLOWED_MOBILE_PREFIXES` verified against an official operator / regulator source.
- [ ] Domains: `sheasy.az` (web), `api.sheasy.az` (API); `sheasy.com`, `www.sheasy.com`, `www.sheasy.az` → `308` to `https://sheasy.az` with path and query.
- [ ] Sentry: `sendDefaultPii=false`, scrubbing, EU region if available.
- [ ] `SUPPORT_EMAIL` set and monitored.

### 8.2 Release checklist (Nigar, before the store submission) — from the security review F-09, F-14

- [ ] **Support runbook with identity check (F-09)**, written by Nigar, reviewed by Leyla, stored in `docs/ops/support-runbook.md`; support = the people with production access named in it. It must state:
  1. Account deletion through support only when the request is sent **from the account email address** (or the master confirms it in the app); never on a request from another address, by phone or by messenger.
  2. Return of an email after «this was not me» (`email_changed` notice): the request must come from the **old** address; the requester forwards the notice (masked new address, date); support finds the account by the masked new address and the change time, sets `users.email` back to the old address, revokes all sessions (`tokens_valid_after = now()`, all refresh families, all devices) and answers to the old address only.
  3. A master without access to the current email who wants to change it (no in-app path, §6.20 rule 7): the request comes **from the new address** and names the account's booking link (slug) and contact phone; support sends a notice to the **current** address that the email will be changed in **7 days** unless the owner answers; any answer from the current address cancels it; after 7 days without an answer support sets the new email, revokes all sessions and devices, and writes to both addresses. ⚠️ Assumption (needs confirmation, Nigar, Q-72).
  4. Every support action is recorded (date, account id, action, who did it, evidence) in a private log outside the repository; no codes, tokens or full emails in chats.
  5. Response time target and the address `SUPPORT_EMAIL`.
- [ ] **Privacy Policy** (Q-56) states (F-14): the email is collected and linked to the user; Google and Apple are sign-in options and what Sheasy receives from them (email, `sub`; no name stored on the server); the email provider as a processor and its region (from R1-06); the Apple refresh token is stored only to revoke the authorization on account deletion; backups ≤ 30 days.
- [ ] **App Store App Privacy** and **Google Play Data Safety** match the Privacy Policy: «Email address — linked to the user, app functionality / account management», «User ID» (provider `sub`), no tracking.
- [ ] Apple Email Communication registration of `sheasy.az` is done (§8.1) — blocker for App Store review.
- [ ] **Google Play closed test** (§11 rule 4): list of ≥ 15 testers ready ≥ 7 days before; closed-testing track created; RC uploaded; ≥ 12 testers opted in for 14 consecutive days (Play Console counter checked on day 1, 7 and 14); production access requested after day 14.
- [ ] Accounts in advance (Q-66): Apple Developer (personal) and Google Cloud OAuth clients before AUTH-02 staging tests / UI-21 on devices; email provider before staging; Nigar warns Tural ≥ 3 working days before each is needed; hosting at the end (D-39).

## 9. Localization — key user-facing texts

| Key | AZ | RU | EN |
|---|---|---|---|
| `auth_continue_apple` | Apple ilə davam et | Продолжить с Apple | Continue with Apple |
| `auth_continue_google` | Google ilə davam et | Продолжить с Google | Continue with Google |
| `auth_continue_email` | E-poçt ilə davam et | Продолжить с e-mail | Continue with email |
| `email_title` | E-poçtunuzu daxil edin | Введите e-mail | Enter your email |
| `email_hint` | Təsdiq kodunu bu ünvana göndərəcəyik | Мы отправим код подтверждения на этот адрес | We will send a verification code to this address |
| `email_send_code` | Kodu göndər | Отправить код | Send code |
| `code_title` | Kodu daxil edin | Введите код | Enter the code |
| `code_sent_to` | {email} ünvanına göndərilən 6 rəqəmli kodu daxil edin | Введите 6-значный код, отправленный на {email} | Enter the 6-digit code sent to {email} |
| `code_check_spam` | Məktub gəlmədi? «Spam» qovluğunu yoxlayın | Письма нет? Проверьте папку «Спам» | No email? Check your Spam folder |
| `auth_slogan` | Siz — peşəkar. Qalanı bizdə. | Вы — профессионал. Остальное — на нас. | You're the pro. We handle the rest. |
| `email_label` | E-poçt | E-mail | Email |
| `email_placeholder` | ad@nümunə.az | имя@пример.az | name@example.az |
| `retry_in` | {time} sonra yenidən cəhd edin | Повторите через {time} | Try again in {time} |
| `err_otp_attempts_left` | Kod yanlışdır. {count} cəhd qaldı | Неверный код. Осталось попыток: {count} | Incorrect code. {count, plural, one{1 attempt} other{# attempts}} left |
| `a11y_loading` | Yüklənir | Загрузка | Loading |
| `a11y_verifying` | Yoxlanılır | Проверяем | Checking |
| `code_resend` | Kodu yenidən göndər | Отправить код снова | Resend code |
| `code_resend_in` | {seconds} san sonra yenidən göndərmək olar | Повторно можно через {seconds} с | You can resend in {seconds} s |
| `code_change_email` | E-poçtu dəyiş | Изменить e-mail | Change email |
| `err_email_invalid` | E-poçt ünvanı düzgün deyil | Неверный адрес e-mail | The email address is not valid |
| `err_otp_invalid` | Kod yanlışdır | Неверный код | Incorrect code |
| `err_otp_expired` | Kodun vaxtı bitib. Yenidən göndərin | Срок действия кода истёк. Отправьте снова | The code has expired. Send again |
| `err_otp_attempts` | Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin | Слишком много попыток. Повторите через 10 минут | Too many attempts. Try again in 10 minutes |
| `err_otp_send_limit` | Çox sayda kod istənilib. Bir az sonra yenidən cəhd edin | Запрошено слишком много кодов. Попробуйте позже | Too many codes requested. Try again later |
| `err_email_send_failed` | Məktubu göndərmək alınmadı. Yenidən cəhd edin | Не удалось отправить письмо. Попробуйте снова | We could not send the email. Try again |
| `err_rate_limited` | Çox sayda sorğu. Sonra yenidən cəhd edin | Слишком много запросов. Попробуйте позже | Too many requests. Try again later |
| `err_social_failed` | Giriş alınmadı. Yenidən cəhd edin | Не удалось войти. Попробуйте снова | Sign-in failed. Try again |
| `err_social_email_unverified` | Bu hesabın e-poçtu təsdiqlənməyib. E-poçt ilə daxil olun | E-mail этого аккаунта не подтверждён. Войдите через e-mail | This account's email is not verified. Continue with email |
| `err_email_taken` | Bu e-poçt başqa hesabda istifadə olunur | Этот e-mail используется в другом аккаунте | This email is used by another account |
| `err_email_sign_in_required` | Bu e-poçtla hesab artıq var. E-poçt ilə daxil olun | Аккаунт с этим e-mail уже есть. Войдите через e-mail | An account with this email already exists. Continue with email |
| `err_reauth_failed` | Təsdiq alınmadı. Yenidən cəhd edin və ya kodu e-poçta göndərin | Подтверждение не удалось. Попробуйте снова или получите код на e-mail | Confirmation failed. Try again or get a code by email |
| `logout_all` | Bütün cihazlardan çıx | Выйти на всех устройствах | Log out on all devices |
| `logout_all_confirm` | Bütün cihazlardan çıxılsın? | Выйти на всех устройствах? | Log out on all devices? |
| `logout_all_body` | Bu telefon daxil olmaqla bütün telefonlarda hesabdan çıxış ediləcək. Yenidən daxil olmaq üçün e‑poçtunuza kod göndəriləcək. | Вы выйдете из аккаунта на всех телефонах, включая этот. Чтобы войти снова, понадобится код из письма на e‑mail. | You will be logged out on every phone, including this one. To sign in again, you'll need a code sent to your email. |
| `logout_all_done` | Bütün cihazlardan çıxış edildi | Выполнен выход на всех устройствах | Logged out on all devices |
| `email_change_code_current` | Təsdiq kodu hazırkı e-poçtunuza göndərildi: {email} | Код подтверждения отправлен на ваш текущий e-mail: {email} | A confirmation code was sent to your current email: {email} |
| `email_change_code_new` | İndi yeni e-poçta göndərilən kodu daxil edin: {email} | Теперь введите код, отправленный на новый e-mail: {email} | Now enter the code sent to your new email: {email} |
| `email_change_no_access` | Köhnə e-poçta girişiniz yoxdur? Dəstək xidmətinə yazın: {supportEmail} | Нет доступа к старому e-mail? Напишите в поддержку: {supportEmail} | No access to your old email? Write to support: {supportEmail} |
| `email_changed_toast` | E-poçt dəyişdirildi. Digər cihazlarda hesabdan çıxış edildi | E-mail изменён. На других устройствах выполнен выход | Email changed. You were logged out on other devices |
| `email_change_maybe_done` (§6.20 rule 8) | E-poçt artıq dəyişdirilmiş ola bilər. Tətbiq yenidən giriş istəsə, yeni ünvanla daxil olun | Возможно, e-mail уже изменён. Если приложение попросит войти, используйте новый адрес | Your email may already be changed. If the app asks you to sign in, use the new address |
| `delete_confirm_apple` | Apple ilə təsdiqlə | Подтвердить через Apple | Confirm with Apple |
| `delete_send_code_email` | Kodu e-poçta göndər | Отправить код на e-mail | Send code by email |
| `err_network` | İnternet bağlantısı yoxdur | Нет подключения к интернету | No internet connection |
| `retry` | Yenidən cəhd et | Повторить | Try again |
| `legal_accept` | Davam etməklə {terms} və {privacy} ilə razılaşırsınız | Продолжая, вы принимаете {terms} и {privacy} | By continuing, you accept the {terms} and {privacy} |
| `legal_terms` | İstifadə şərtləri | Условия использования | Terms of Use |
| `legal_privacy` | Məxfilik siyasəti | Политику конфиденциальности | Privacy Policy |
| `err_legal_version` | Şərtlər yeniləndi. Yeni hesab yaratmaq üçün tətbiqi yeniləyin | Условия обновились. Чтобы создать аккаунт, обновите приложение | The terms have been updated. Update the app to create an account |
| `email_private_relay` | Apple-ın gizli ünvanı | Скрытый адрес Apple | Apple private address |
| `onb_phone_label` | Telefon nömrəniz | Ваш номер телефона | Your phone number |
| `onb_phone_hint` | Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək | Клиенты будут звонить на этот номер после записи | Clients will call this number after booking |
| `a11y_step` | Addım {n} / {total} | Шаг {n} из {total} | Step {n} of {total} |
| `onb_sector_title` | İxtisasınız nədir? | Ваша специализация? | Your specialization? |
| `onb_sector_hint` | İşlədiyiniz sahələri seçin. Online qeyd səhifənizdə göstəriləcək | Выберите сферы, в которых работаете. Они будут на странице онлайн-записи | Choose the areas you work in. They will appear on your booking page |
| `onb_sector_save` | Saxla və davam et | Сохранить и продолжить | Save and continue |
| `skip` | Keç | Пропустить | Skip |
| `onb_name_title` | Adınız | Ваше имя | Your name |
| `onb_name_sub` | Online qeyd səhifənizdə və salamlamada göstərilir | Показывается на странице онлайн-записи и в приветствии | Shown on your booking page and in the greeting |
| `onb_name_label` | Ad və soyad | Имя и фамилия | Full name |
| `onb_name_placeholder` | Məs.: Aynur Məmmədova | Напр.: Айнур Мамедова | E.g.: Aynur Mammadova |
| `onb_name_hint` | Müştərilər sizi bu adla görəcək | Клиенты увидят вас под этим именем | Clients will see you by this name |
| `err_name_invalid` | Ad 2–60 hərfdən ibarət olmalıdır | Имя: от 2 до 60 букв | Name must be 2–60 letters |
| `err_phone_incomplete` (text changed by TECH-107) | Nömrə tam deyil. Nümunə: 50 123-45-67 | Номер неполный. Пример: 50 123-45-67 | The number is incomplete. Example: 50 123-45-67 |
| `phone_format_hint` (TECH-107) | 9 rəqəm yazın. Nümunə: 50 123-45-67 | Введите 9 цифр. Пример: 50 123-45-67 | Enter 9 digits. Example: 50 123-45-67 |
| `onb_name_or_phone` (TECH-107) | Adınızı və ya nömrənizi yazın, ya da «Keç» düyməsinə basın | Введите имя или номер либо нажмите «Пропустить» | Enter your name or number, or tap “Skip” |
| `err_phone_invalid` | Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin | Не удаётся сохранить этот номер. Проверьте и попробуйте снова | This number can't be saved. Check it and try again |
| `onb_continue` | Davam et | Продолжить | Continue |
| `onb_hours_title` | İş saatları | Рабочие часы | Working hours |
| `onb_hours_hint` | Müştərilər yalnız bu saatlarda online qeyd edə biləcək | Клиенты смогут записаться онлайн только в эти часы | Clients can book online only during these hours |
| `onb_days_label` | İş günləri | Рабочие дни | Working days |
| `onb_hours_label` | Saatlar | Часы | Hours |
| `onb_hours_start` / `onb_hours_end` | Başlama / Bitmə | Начало / Конец | Start / End |
| `err_no_days` | Ən azı 1 iş günü seçin | Выберите хотя бы 1 рабочий день | Choose at least 1 working day |
| `err_hours_order` | Başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало должно быть раньше окончания | Start must be before end |
| `onb_hours_later` (value changed 22.12.2026, FB-12) | İstirahət günlərini və ayrı günlər üçün fasiləni sonra Ayarlar → İş qrafiki bölməsində dəyişə bilərsiniz. | Выходные и перерыв для отдельных дней можно изменить позже: Настройки → График работы. | You can change days off and breaks for single days later in Settings → Work schedule. |
| `onb_break_label` (FB-12) | Ümumi fasilə | Общий перерыв | Common break |
| `onb_break_hint` (FB-12) | Bütün iş günlərinə tətbiq olunur. Bu vaxt online qeyd bağlıdır | Применяется ко всем рабочим дням. В это время онлайн-запись закрыта | Applies to all working days. Online booking is closed at this time |
| `onb_hours_save` | Saxla | Сохранить | Save |
| `welcome_named` | Xoş gəlmisiniz, {firstName}! | Добро пожаловать, {firstName}! | Welcome, {firstName}! |
| `welcome_no_name` | Xoş gəlmisiniz! | Добро пожаловать! | Welcome! |
| `welcome_body` | Hesabınız hazırdır. Xidmətlərinizi əlavə edin və online qeyd linkinizi müştərilərlə paylaşın. | Аккаунт готов. Добавьте услуги и поделитесь ссылкой онлайн-записи с клиентами. | Your account is ready. Add your services and share your booking link with clients. |
| `welcome_cta` | Başlayaq | Начнём | Let's start |
| `weekday_full_names` | Bazar ertəsi,Çərşənbə axşamı,Çərşənbə,Cümə axşamı,Cümə,Şənbə,Bazar | Понедельник,Вторник,Среда,Четверг,Пятница,Суббота,Воскресенье | Monday,Tuesday,Wednesday,Thursday,Friday,Saturday,Sunday |
| `missing_contact_phone` | Telefon nömrənizi yazın | Укажите номер телефона | Add your phone number |
| `appt_call` | Zəng et | Позвонить | Call |
| `appt_message` | Mesaj | Написать | Message |
| `wa_reminder` | Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! {masterName} | Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! {masterName} | Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! {masterName} |
| `wa_reminder_no_name` | Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! | Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! | Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! |
| `err_phone_not_allowed` | Yalnız Azərbaycan mobil nömrələri qəbul edilir | Принимаются только мобильные номера Азербайджана | Only Azerbaijani mobile numbers are accepted |

Key notes: `err_phone_not_allowed` is only for a **client** phone (`PHONE_NOT_ALLOWED` exists only on the online booking `clientPhone`, §6.13 rule 2); it is never shown for the master's contact phone, where landlines are allowed (§6.1 rule 2) — that field uses `err_phone_incomplete` / `err_phone_invalid`. `weekday_full_names` is one comma-separated string of 7 names, Monday first; the app splits it at `,`. `retry_in` `{time}`: < 60 min → `m:ss`; ≥ 60 min → `{h} saat {m} dəq` / `{h} ч {m} мин` / `{h} h {m} min` (A2-sign-in §7). `a11y_*` keys are screen-reader labels only.

| `err_service_exists` | Bu adda xidmət artıq var | Услуга с таким названием уже есть | A service with this name already exists |
| `schedule_title` | İş qrafiki | График работы | Work schedule |
| `wh_break` | Fasilə | Перерыв | Break |
| `wh_break_outside` | Fasilə iş saatlarının içində olmalıdır | Перерыв должен быть внутри рабочего времени | The break must be within working hours |
| `wh_break_overlap` | Fasilələr üst-üstə düşür | Перерывы пересекаются | Breaks overlap |
| `days_off_title` | İstirahət günləri | Выходные дни | Days off |
| `err_day_off_overlap` | Bu tarixlər artıq istirahət günlərinə daxildir | Эти даты уже входят в выходные | These dates are already in your days off |
| `conflicts_body` | {count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın | {count, plural, one{# запись не попадает} few{# записи не попадают} other{# записей не попадают}} в новый график. Они не отменены — свяжитесь с клиентами | {count, plural, one{# appointment falls} other{# appointments fall}} outside your new schedule. They are not cancelled — contact the clients |
| `conflicts_banner` | {count} qeyd qrafikdən kənardadır | {count, plural, one{# запись} few{# записи} other{# записей}} вне графика | {count, plural, one{# appointment} other{# appointments}} outside your schedule |
| `appt_overlap_confirm` | Bu vaxtda artıq qeyd var. Yenə də saxlansın? | На это время уже есть запись. Всё равно сохранить? | There is already an appointment at this time. Save anyway? |
| `appt_cancel_online_hint` | Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir | Сообщите клиенту — Sheasy не отправляет клиенту уведомлений | Let the client know — Sheasy does not notify clients |
| `badge_online` | Online | Онлайн | Online |
| `status_scheduled/completed/cancelled/no_show` | Gözlənilir / Tamamlandı / Ləğv edildi / Gəlmədi | Ожидается / Завершено / Отменено / Не пришёл | Upcoming / Completed / Cancelled / No-show |
| `booking_link_title` | Online qeyd | Онлайн-запись | Online booking |
| `booking_not_ready` | Online qeyd üçün tamamlayın: | Для онлайн-записи заполните: | To enable online booking, complete: |
| `phone_shown_to_client` | Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir | Ваш номер показывается клиенту после записи | Your number is shown to the client after booking |
| `push_disabled_warning` | Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz | Уведомления выключены — вы можете пропустить новые записи | Notifications are off — you may miss new bookings |
| `web_book_cta` | Qeydiyyatı təsdiqlə | Подтвердить запись | Confirm booking |
| `web_booking_confirmed` | Qeydiyyatınız təsdiqləndi | Ваша запись подтверждена | Your booking is confirmed |
| `web_call_to_change` | Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin | Чтобы отменить или перенести, позвоните мастеру | To cancel or reschedule, call the master |
| `web_slot_taken` | Bu vaxt artıq tutulub. Başqa vaxt seçin | Это время уже занято. Выберите другое | This time is already taken. Choose another |
| `web_booking_unavailable` | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
| `web_no_slots_horizon` | Yaxın 30 gündə boş vaxt yoxdur | В ближайшие 30 дней свободного времени нет | No free time in the next 30 days |
| `web_limit_generic` | İndi online yazılmaq alınmadı. Ustaya özünüz bildiyiniz yolla yazın | Сейчас записаться онлайн не получилось. Свяжитесь с мастером привычным способом | Online booking didn't work this time. Contact the master the way you usually do |
| `web_captcha_failed` | Yoxlama alınmadı. Yenidən cəhd edin | Проверка не пройдена. Попробуйте снова | Verification failed. Try again |
| `web_baku_time` | Bakı vaxtı ilə | По бакинскому времени | Baku time |
| `web_not_found` | Səhifə tapılmadı | Страница не найдена | Page not found |
| `web_consent` (key in the page: `form.consent_line`; FB-21) | Qeydiyyatı təsdiqləməklə [Məxfilik siyasəti] ilə razılaşırsınız | Подтверждая запись, вы соглашаетесь с [Политикой конфиденциальности] | By confirming the booking, you agree to the [Privacy Policy] |
| `push_booking_title` | Yeni online qeyd | Новая онлайн-запись | New online booking |
| `push_booking_body` | {clientName} · {serviceName} · {date}, {time} | {clientName} · {serviceName} · {date}, {time} | {clientName} · {serviceName} · {date}, {time} |

Removed: `err_service_limit` (D-45), `web_limit_per_master` (D-48 — revealed another person's bookings); with D-56 all phone/SMS/password keys: `err_phone_registered`, `err_invalid_credentials`, `err_login_locked`, `err_password_policy`, `err_password_too_long`, `err_password_common`, `err_password_contains_phone`, `strength_weak/fair/good/strong`, and the SMS wording of `err_otp_send_limit`. `err_phone_not_allowed` stays for the client phone on the booking page.
Email texts (backend resources, by `users.locale` or the request `locale`; plain text + simple HTML with the same content; no images, no tracking):

| Key | AZ | RU | EN |
|---|---|---|---|
| `email_code_subject` | Sheasy təsdiq kodu | Код подтверждения Sheasy | Your Sheasy verification code |
| `email_code_body` | Sheasy-yə giriş kodunuz: {code}. Kod 10 dəqiqə etibarlıdır. Kodu heç kimə deməyin. Əgər bu siz deyilsinizsə, bu məktubu nəzərə almayın. | Ваш код для входа в Sheasy: {code}. Код действует 10 минут. Никому его не сообщайте. Если это были не вы, просто проигнорируйте письмо. | Your Sheasy sign-in code: {code}. It is valid for 10 minutes. Do not share it with anyone. If this was not you, ignore this email. |
| `email_delete_subject` | Sheasy hesabının silinməsi | Удаление аккаунта Sheasy | Deleting your Sheasy account |
| `email_delete_body` | Hesabınızı silmək üçün kod: {code}. Kod 10 dəqiqə etibarlıdır. Hesab silindikdən sonra məlumatları bərpa etmək mümkün olmayacaq. Əgər bu siz deyilsinizsə, bu məktubu nəzərə almayın. | Код для удаления аккаунта: {code}. Код действует 10 минут. После удаления данные восстановить нельзя. Если это были не вы, проигнорируйте письмо. | Code to delete your account: {code}. It is valid for 10 minutes. After deletion your data cannot be restored. If this was not you, ignore this email. |
| `email_change_subject` | Sheasy: yeni e-poçtun təsdiqi | Sheasy: подтверждение нового e-mail | Sheasy: confirm your new email |
| `email_change_body` | Yeni e-poçtu təsdiqləmək üçün kod: {code}. Kod 10 dəqiqə etibarlıdır. Əgər bu siz deyilsinizsə, bu məktubu nəzərə almayın. | Код для подтверждения нового e-mail: {code}. Код действует 10 минут. Если это были не вы, проигнорируйте письмо. | Code to confirm your new email: {code}. It is valid for 10 minutes. If this was not you, ignore this email. |
| `email_change_current_subject` | Sheasy: e-poçtun dəyişdirilməsi | Sheasy: смена e-mail | Sheasy: change of your email |
| `email_change_current_body` | Hesabınızın e-poçtunu {newEmailMasked} ünvanına dəyişmək üçün kod: {code}. Kod 10 dəqiqə etibarlıdır. Əgər bunu siz etmirsinizsə, kodu heç kimə deməyin və tətbiqdə Ayarlar → «Bütün cihazlardan çıx» seçin. | Код для смены e-mail вашего аккаунта на {newEmailMasked}: {code}. Код действует 10 минут. Если это не вы, никому не сообщайте код и выберите в приложении Настройки → «Выйти на всех устройствах». | Code to change your account email to {newEmailMasked}: {code}. It is valid for 10 minutes. If this was not you, do not share the code and choose Settings → “Log out on all devices” in the app. |
| `email_changed_subject` | Sheasy hesabınızın e-poçtu dəyişdirildi | E-mail вашего аккаунта Sheasy изменён | The email of your Sheasy account was changed |
| `email_changed_body` | Hesabınızın e-poçtu {newEmailMasked} ünvanına dəyişdirildi. Əgər bunu siz etməmisinizsə, dərhal bizə yazın: {supportEmail}. | E-mail вашего аккаунта изменён на {newEmailMasked}. Если это были не вы, срочно напишите нам: {supportEmail}. | Your account email was changed to {newEmailMasked}. If this was not you, write to us right away: {supportEmail}. |

`{supportEmail}` = config `SUPPORT_EMAIL` (address is set by Nigar with Tural before release; it is also stated in the Privacy Policy).


## 10. Decisions applied and open questions

### 10.1 Closed — applied in this version

| Was | Closed by | Result in spec |
|---|---|---|
| Q-30, Q-36, Q-38, Q-40, Q-44…Q-47 | D-41 | Registration order and 10 sectors; short link + localized redirect; slot constants; no auto-complete; tab 4 = Clients; reset + deletion in R1; tel: in Free; `traceId` |
| Q-31, Q-32, Q-33, Q-39, Q-41, Q-42 | D-48 | §6.1–6.4, §6.13, §6.14, §6.16, §8 |
| Q-34 | D-43 | §6.9 work schedule, §6.12 |
| Q-35 | D-44 | §3.2, §6.13 rule 13, US-C-01 |
| Q-15, Q-37 | D-45 | §2, §6.8 rule 6 |
| Q-43 | D-46 | §6.15 |
| Q-48 | D-47 | header «Domains», §6.6, §8.1 |
| Q-14 | D-56 | SMS provider no longer needed; §6.2 email sending abstraction (provider — Qabil) |
| — | D-57, D-60 | §6.17, US-M-11 |
| — | D-58 | §11 |
| — | D-59 | §6.18, §6.19, `data-models.md` |
| Q-98 | D-381 | Income for a period is in R1 in a simple form: §3.1, US-M-13, §6.10a |
| Q-68 (a–h) | Security review `docs/security/R1-auth-passwordless-review.md` (Leyla), all findings F-01…F-14 accepted by Nigar 2026-11-29 | (a) TTL 600 s kept; (b) limits kept, now configuration + metric + runtime cap override (§6.2 rules 7, 13); (c) no Google nonce, use it if the SDK supports it; (d) fail-soft kept + alert (§6.3 rule 4); (e) automatic linking only for trusted addresses, else `409 EMAIL_SIGN_IN_REQUIRED` (§6.3 rule 5.2); (f) no server-to-server notifications in R1 (planned R1.1); (g) **changed**: email change confirmed by the current and the new address, other sessions revoked (§6.20); (h) deletion by code or by Apple re-authentication, support runbook (§6.15 rules 1a, 8; §8.2). Also: atomic code check (§6.2 rule 8), superseded refresh pairs (§6.4 rule 4), log out on all devices (§6.4 rule 8), Keychain accessibility (§6.4 rule 7), Apple token AAD + key version (§6.3 rule 4) |
| Q-64 | Tural, 2026-11-29 (security ✅ Leyla) | No password: sign-in only by email code, Google, Apple (§6.2) |
| Q-65 | Tural, 2026-11-29 | No company / sole proprietorship → **personal** Google Play developer account → mandatory closed test ≥ 12 testers × 14 consecutive days before production access, as a separate release stage (§11 rule 4) |
| Q-66 | Tural, 2026-11-29 | Apple Developer Program — **personal** account. Apple Developer, Google Cloud OAuth clients and the email provider account are created in advance, when the first task needs them (Nigar warns Tural beforehand); hosting accounts at the end (D-39) |
| Q-60 (a–f) | Same review | All accepted; a and e with refinements: superseded refresh pairs (§6.4 rule 4); Keychain `first_unlock_this_device` (§8 rule 9) |
| Q-57 | D-49 (29.11.2026), changed by D-136 (Tural, 22.12.2026) and D-152 | Special hours on one date are in R1: own working period and breaks, shorter or longer than the week; a closed date stays a day off (§3.1, §6.9, §6.12; FB-10). D-136 replaces the «no special hours in R1» part of D-49 |
| Q-58 | D-49 | 0–3 breaks per working day, strictly inside working hours, 15-min grid, no buffer around breaks (§6.9.1 rule 3, §6.12 rule 6) |
| Q-59 | D-49 | Conflicts are never auto-cancelled; list after save + banner; manual appointments outside hours included; no «dismiss»; manual appointments on days off allowed without warning (§6.9.3) |

### 10.2 Open (from 2026-11-29, D-43…D-48)

None: Q-57…Q-59 were closed by D-49; Q-57 was changed by D-136 (§10.1).

### 10.3 Open (added 2026-11-29 with D-56…D-60)

| # | Topic | Chosen (recommended) | Confirms |
|---|---|---|---|
| Q-67 | Contact phone required for booking readiness; phone field in the onboarding name step | Yes, both (§6.7, US-M-02) | Nigar |
| Q-71 | Google `azp` check (F-13) | Separate config `GOOGLE_AZP_CLIENT_IDS` (iOS + Android client ids), because the Android token `azp` is the Android client id, not in `GOOGLE_CLIENT_IDS` (§6.3 rule 2) | Leyla |
| Q-73 | Time of the Google Play production-access decision after the closed test | Plan ≥ 7 days in the release date (§11 rule 4.6) | Nigar |
| Q-72 | Change of email through support without access to the current address (F-09) | Request from the new address + slug + contact phone; 7-day notice to the current address, cancelled by any answer from it (§8.2) | Nigar |
| Q-69 | «Mesaj» details | Reminder text only for `scheduled`; language = app language; landlines not filtered; editing happens in WhatsApp (no in-app editor) | Nigar |
| Q-70 | Domain events | 10 event types, no PII, deleted with the account, no retention job, no client-side (UI) events in R1 | Nigar |

## 11. Launch (D-58)

1. No closed beta stage: R1 goes to the whole market, on **iOS and Android at the same time**. The release candidate is checked by the team (Idrak's regression R1-07 + Tural's manual checklist) on real iOS and Android devices; TestFlight and Google Play internal testing are only the technical channels for installing that candidate, not a stage with external users.
2. Both store submissions are prepared together; the public release is the day both apps are approved (the earlier-approved one is held with manual release).
3. Store rules that R1 already satisfies: Sign in with Apple next to Google on iOS (App Store guideline 4.8); in-app account deletion with Apple token revocation (5.1.1(v)); privacy forms matching the Privacy Policy (`docs/SECURITY.md`).
4. **Google Play closed test — separate release stage (Tural, Q-65 closed 2026-11-29).** There is no company or sole proprietorship, so Google Play is a **personal** developer account. Observed in Google Play Console Help (checked 2026-11-29, page "App testing requirements for new personal developer accounts"): personal accounts created after 13 November 2023 must run a **closed test with at least 12 testers opted in for 14 consecutive days** before they can apply for production access. Stage rules:
   1. It is a store formality, not a beta stage with feedback duties (D-58 stays: one public release on iOS and Android together).
   2. Testers: masters Tural knows, ≥ 12 people with an Android phone and a Google account, plus spare testers so that ≥ 12 stay opted in for all 14 days (target 15). Nigar collects the list (Google account emails, kept outside the repository) with Tural ≥ 7 days before the stage starts.
   3. Start: the day the first release candidate passes Idrak's smoke test and is uploaded to the closed-testing track; runs **in parallel with the final regression R1-07**.
   4. Testers use the app on the production backend with real accounts — so the first production deploy (needs Tural's consent, CLAUDE.md) happens before the stage starts; the Privacy Policy and Terms must already be published (Q-56), the Data Safety form filled (§8.2).
   5. After day 14: apply for production access in Play Console (answers about the test prepared by Nigar), then the production review; iOS is held with manual release until Android is approved (rule 2).
   6. Release date ≥ RC date + 14 days + the Play production-access decision (its duration was not checked; plan ≥ 7 days ⚠️ Assumption, Nigar, Q-73).
   7. Apple Developer Program is a **personal** account (Tural, Q-66): the App Store shows Tural's personal name as the seller.

## 12. Change history

| Date | Change |
|---|---|
| 2026-11-28 | First version (D-28…D-41) |
| 2026-11-29 | Schedule, no limits, immediate deletion, domains, security review (D-43…D-48) |
| 2026-11-29 | Security review of passwordless sign-in (F-01…F-14): email change by both addresses + other sessions revoked; atomic code check; trusted-domain linking + `EMAIL_SIGN_IN_REQUIRED`; limits as config + metric + runtime cap; superseded refresh pairs; log out on all devices; Apple re-auth for deletion; Apple token AAD/version; support runbook and store privacy checklist (§8.2); Keychain accessibility; no mocks in release; `azp`; OpenAPI 0.5.0; Q-64 security ✅, Q-68 closed; new Q-71, Q-72. Tural decisions: Q-64 (no password), Q-65 (personal Google Play → closed test stage §11 rule 4), Q-66 (accounts in advance, Apple personal); new Q-73 |
| 2026-11-29 | **Sign-in reworked (D-56):** registration by phone with SMS OTP, phone + password login, password policy (D-22), login lockout, password reset by SMS and the global SMS cap were removed; replaced by email code / Google / Apple, email cap, change of email, deletion by email code. Master phone is now an unverified contact field. WhatsApp quick actions (D-57, D-60), launch without beta (D-58), business workspace + entitlements + events (D-59). |
| 2026-12-22 | Support runbook SUP-T7, SUP-T8 (Rufat, on Leyla's review of `docs/ops/support-runbook.md`): every change of email is recorded in `email_change_log` (§6.20 rule 4); account deletion is locked for 7 days after a change of email — `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE` (§6.15 rule 1b). OpenAPI 0.5.1. |
| 2026-12-22 | Name rules (D-139, D-140; AUD-02, PR #200): §6.11 rule 9 split into 9a master `displayName` (strict, unchanged), 9b client names (any visible characters, 2 visible characters to 60 code points) and 9c public booking (`://`, `www.`, `@`, phone number `\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}` after NFKC → `format`); §6.5 rule 1, §6.11 rule 4, §6.13 rule 1 updated |
| 2026-12-23 | DOC-04, synchronisation with decisions D-136…D-184 (Sergei): special hours on one date in scope (§3.1, §3.2, §6.9, §6.12; D-136, D-152; Q-57 closed); onboarding common break 13:00–14:00 (US-M-02, §6.9.1 rule 6; D-147); master address (§3.1, §6.5 rule 9; D-137, D-138, D-162, D-166); price of a completed appointment (§6.10 rule 7; D-146); client-name rule 9b after TECH-64 B-1…B-3 (U+200D between emoji, three tag flags, blank symbols) and 9c note (D-154, D-178); public page without cache (§5.2, §6.6 rules 10–11, §7 E12, §8 rule 2; TECH-62, TECH-65); API version 0.9.0 |
| 2026-12-23 | Batch 5 (TECH-69, Sergei): §6.20 rule 8 — the app shows the hint `email_change_maybe_done` after an uncertain result of step 3, and the empty sign-in field, no server change (TECH-68, D-187, D-190, D-193); §9 key `email_change_maybe_done` (EN «email», as built). |
| 2026-12-23 | CLIENT-02 (Sergei): §6.11 rule 10 — a master deletes a client, appointments and amounts stay (D-211, D-219); API version 0.9.2 (`DELETE /v1/clients/{clientId}`, `CLIENT_HAS_APPOINTMENTS`, nullable `client`) |
| 2026-12-30 | FB-21 (Sergei): consent on the booking page is one line under the button with a link to the Privacy Policy, no checkbox; the tap on «Qeydiyyatı təsdiqlə» is the consent (D-382). §3.1, US-C-01, §6.13 rule 3, §9 `web_consent`. Server unchanged. |
| 2026-12-30 | FB-17 (Sergei): simple income for a period is in R1 (D-381) — §2, §3.1, §3.2, US-M-13, §6.10a, §10.1. The chart, top services, expenses and the finance screen stay in release 2. API and data model unchanged. |
| 2026-12-30 | Client deletion is in R1 (D-219): removed from §3.2, named in §3.1 and US-M-07 (Sergei). §6.11 rule 10 unchanged. |
