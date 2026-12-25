## 🎫 TASK: [AN-01] Internal product analytics: metric rules, four signals, reports

Status: PO answers (D-295) and Leyla's review of 2026-12-25 (D-296) included; repeat look by Leyla; T1 answered by Tural on 2026-12-25: a booking the master later cancelled counts (D-298); wording after the repeat look and the place of the weekly totals (D-304) · Author: Sergei · 2026-12-25
Base: `chore/acceptance-all-22-12`, commit `12ee7c2` (migrations V1–V10, OpenAPI 0.9.2). «Observed» below describes this code.
Decisions: D-245 (goal), D-246 (four signals), D-247, D-248 (package), D-46 (account deletion), D-219 (client deletion), D-59 (events), D-295 and D-296 (PO answers, review), D-298 (Tural: a booking the master later cancelled counts for the goal; Q-95 closed), D-304 (weekly totals stay outside the repository). Open: Q-91 (dashboard tool).
Plan: «Аналитика Sheasy: цели, метрики, дашборд», https://claude.ai/artifact/S3Umky73yFP3EMotgXBpKy
Free and Pro: identical. Nothing here is gated or visible to masters, except the onboarding question (§4.4).

### Context

The team must see every week whether masters get bookings from clients through their link, and where masters are lost. Most data is already in the database; four signals are missing and cannot be restored later. This is an internal report for Tural and the team. The «Analytics» section for masters is a different feature (release 2).

### Scope

- One calculation rule and one checked number per metric (§1–§3).
- Four signals: trace of a deleted account, link shared, booking page opened, «where did you hear about us» (§4).
- Report views and a read-only database login (§5), security requirements (§6).
- Tasks AN-02…AN-07 with acceptance criteria (§8).

How we know it works: AN-07 shows the ten metrics of §2, and Idrak's hand count of the control data (§3) gives the same numbers.

## 1. Common rules

1. **Week.** Monday 00:00:00 to the next Monday 00:00:00 (exclusive), time zone `Asia/Baku`. A week is written as the date of its Monday. The current week is shown, marked as not finished (`is_complete = false`).
2. **Creation date.** «Booked in week W» uses `appointments.created_at`, «took place in week W» uses `appointments.starts_at`. Only no-shows use the second one.
3. **Self-booking is not counted.** An appointment whose client phone equals the master's own contact phone is a test of the page. It is marked once, when the appointment is created (`appointments.self_booking`, §1.1), and excluded from every metric and step.
4. **Team accounts are not counted.** `businesses.analytics_excluded = true` removes the account, its appointments and its page counters from every report; its deletion leaves no trace row. The flag is set by an engineer through SQL, like `blocked_at`; no API reads or returns it. Nigar keeps the list of team accounts, store-review accounts included. Reports are calculated live, so a flag set later also corrects the past. It must be set before such an account is deleted.
5. **Any status counts** in «booked» metrics (`scheduled`, `completed`, `cancelled`, `no_show`). A client cannot cancel in Sheasy (D-44), so `cancelled` is always an action of the master and has its own metric. Confirmed by Tural on 2026-12-25 (D-298; Q-95, T1).
6. **Deleted clients.** An appointment of a deleted client (`client_id IS NULL`) still counts: the booking happened. Rule 3 does not depend on the client row.
7. **Percent** = 100 × numerator / denominator, one decimal, half up. Denominator 0 → no value (`NULL`, shown as «—»), never 0%.
8. **Small numbers.** While fewer than 30 accounts are registered (deleted ones included, team accounts excluded), the dashboard shows «n of m» without percent.
9. **History** is shown for 52 weeks.
10. **What changes in the past.** Cohort metrics (3, 4, 5) stay correct after an account is deleted: the trace row takes its place (except when the trace could not be written, §4.1 rule 1). Weekly metrics (1, 2, 6, 7, 8, 9) are calculated from live accounts, so a past week gets smaller when an account is deleted. Accepted (D-295). The PO writes the totals of every finished week into a file in the shared project folder. They never get into the repository, which is public: not into documents, pull requests, issues or screenshots (D-304). Whether to publish any figure is Tural's decision; until he decides, nothing is published.

### 1.1 Self-booking after the client is deleted

Observed: `ClientRepository.delete` sets `appointments.client_id = NULL`, clears `online_bookings.client_phone_hash` and deletes the client row (CLIENT-02). After that nothing in the database says that the booking came from the master's own number. The prototype compares the live client phone, so such a booking starts to count. The same happens without a deletion when the master changes the contact phone later. On the control data of §3 the prototype's comparison gives 3 masters instead of 2 (checked).

| Option | Price | Result |
|---|---|---|
| **A. Column `appointments.self_booking`, set at creation (recommended, used here)** | One boolean column in the AN-02 migration, one comparison in the two places that create an appointment, a one-time backfill of existing rows, tests. Size S, inside AN-02 | Correct after client deletion, change of the client's phone and change of the master's phone. Stores no phone and no hash |
| B. Keep the phone hash of deleted clients | No new column, but CLIENT-02 promises to erase it | Breaks an accepted privacy rule; rejected |
| C. Accept the error | 0 | One master who tests the page and then deletes the test client counts as a success of the main goal |

Rule for A: `self_booking = true` when at the moment of creation the client's phone is not null and equals `businesses.contact_phone`, for `manual` and `online`. Never changed later, also when the client of the appointment is replaced. Never returned by the API. Known limit of every option: a test from another phone number is counted as a real booking.

## 2. Metrics

`self` = `self_booking`, `team` = `analytics_excluded`. All rules already include §1 rules 3 and 4. Expected numbers are for the control data of §3.

| # | Metric | Rule | Control result |
|---|---|---|---|
| 1 | **Main: masters with an online booking** (goal: 100, D-245) | Number of masters with ≥ 1 appointment `source = online` created in week W | week −1: **2** (A, E) |
| 2 | Active masters | Number of masters with ≥ 3 appointments, any source, created in week W | week −1: **2** (A, C) |
| 3 | Ready to accept bookings | Accounts registered in week W that are ready ÷ all accounts registered in week W. Ready = display name, contact phone, ≥ 1 service active, public and not deleted, ≥ 1 working day, online booking on, not blocked. State now; for a deleted account, state at deletion | cohort −8: 3 of 4 = **75.0%** |
| 4 | First online booking in 14 days | Accounts registered in week W with ≥ 1 online appointment created before `registered_at + 14 × 24 h` (exclusive) ÷ all accounts registered in week W. Shown when the whole week is mature: Monday W + 21 days ≤ now | cohort −8: 1 of 4 = **25.0%**; cohort −1: no value yet |
| 5 | Retention in week 4 | Accounts registered in week W with ≥ 3 appointments, any source, created from `registered_at + 21 × 24 h` (inclusive) to `+ 28 × 24 h` (exclusive), i.e. days 22–28, ÷ all accounts registered in week W. An account deleted before day 28 ended is not retained. Shown when Monday W + 35 days ≤ now | cohort −8: 1 of 4 = **25.0%** |
| 6 | Share of online bookings | Appointments `source = online` created in week W ÷ all appointments created in week W | week −1: 3 of 7 = **42.9%** |
| 7 | No-shows | `no_show` ÷ (`completed` + `no_show`), appointments with `starts_at` in week W, any source. `scheduled` in the past and `cancelled` are in neither part | week −1: 1 of 4 = **25.0%** |
| 8 | Cancelled online bookings | Online appointments created in week W with status `cancelled` now ÷ online appointments created in week W | week −1: 2 of 3 = **66.7%** |
| 9 | Page openings that became bookings | Online appointments created in week W ÷ sum of `opened` for the days of week W. Not cut at 100%: one opening can give two bookings, and a lost signal lowers the denominator | week −1: 3 of 10 = **30.0%** |
| 10 | Deleted accounts | Number of accounts deleted in week W, split by the last step reached | week −1: **1**, last step 4 |

**Steps of the path** (funnel of block 2 and «last step»). Each step is counted by its own condition, so a later step can be reached without an earlier one. The last step is the highest one reached.

| Step | Condition |
|---|---|
| 1 Registered | the account exists |
| 2 Ready | metric 3 |
| 3 Shared the link | ≥ 1 event `link.shared` |
| 4 Page opened | ≥ 1 day with `opened > 0` |
| 5 First online booking | metric 4 |
| 6 Retained | metric 5 |

How to read them: metric 7 depends on masters closing their appointments; metric 9 includes the master's own openings, because we do not recognise visitors.

## 3. Control data

Weeks are relative to the current week: `M(0)` = Monday 00:00 Baku of the current week, `M(−1)` = one week earlier. `r = M(−8) + 1 day`, `w = M(−1)`. Phones are fictional.

| Account | Registered | State | Signals |
|---|---|---|---|
| A | r | ready | shared; opened 1 on day r; on day w opened 6, service 3 |
| B | r | ready | shared; opened 1 on day r; on day w opened 2, service 1 |
| C | r | not ready (no name, service, working day) | none |
| D | r | ready | shared; opened 1 on day r; 5 on day w. **Deleted in week −1** |
| E | w + 1 day | ready | on the last day of week −1 opened 2, service 1 |
| T (team, `analytics_excluded`) | r | ready | shared; on day w opened 9, service 9. Deleted in week −1 |

| Account | Appointments: source, status, created → starts |
|---|---|
| A | online, completed, r + 5 d → r + 6 d · manual, completed: created r + 21 d, r + 24 d, r + 28 d − 1 s, each starts 1 day later (the last: r + 29 d) · online, completed, w + 1 h → w + 1 d · online, **cancelled**, w + 1 d → w + 2 d · manual, scheduled, **M(0) − 1 s** → M(0) + 1 d · manual, no_show, **w − 1 s** → w + 3 d. The client of all these rows is then **deleted** |
| B | online, completed, **self**: r + 3 d → r + 4 d and w + 2 d → w + 3 d. The self client is then **deleted** |
| C | manual, completed: created **r + 21 d − 1 s**, r + 22 d, **r + 28 d** · in week −1, created w + 1 d → w + 2 d: two completed, one still scheduled |
| D | online, completed, created exactly **r + 14 d** |
| E | online, cancelled, w + 3 d → w + 5 d |
| T | 5 × online, completed, w + 1 d → w + 2 d |

Expected full rows:

- `weekly`, week −1: registered 1, deleted 1, active 2, masters with online booking 2, created 7, online 3, online cancelled 2, completed 3, no-show 1, opened 10, service selected 5.
- `cohorts`, week −8, the same before and after D is deleted: registered 4, ready 3, shared 3, opened 3, first online 1, retained 1. Without the trace row the deletion would turn 1 of 4 into 1 of 3.
- `deleted_account_stats`: one row (week −8, week −1, ready, shared, opened = true; first online, retained = false; accounts 1). Nothing for T.

Checked 2026-12-25 by the author on PostgreSQL 16 with migrations V1–V10: the reference SQL of §9 gives these numbers; the daily job keeps the counters, also with parallel deletions; a broken trace table does not stop the deletion; the login reads only the five views. Not checked: real data (there is no production database) and Java code (not written).

T1 is answered «cancelled counts» (D-298), so metric 1 for week −1 is **2**. Had cancelled bookings been left out, it would be **1** (A).

## 4. Signals

### 4.1 Trace of a deleted account

1. In the transaction of the account deletion (release-1 §6.15 rule 3), before the business is deleted, the server adds the account to `deleted_account_stats`. Both ways of deletion (in the app and by support) use `AccountDeletionService.delete`, so both leave it. If the deletion rolls back, so does the trace. **The deletion always completes:** the trace is written inside a savepoint; any failure rolls back only the trace, the deletion goes on with the usual answer, and the server writes `ERROR deleted_account_trace_failed` with the class of the error and without ids, page address or other data of the account. A team account writes no row; that is not a failure.
2. The table holds **counters**, not one row per person: five yes/no steps, two weeks and the number of accounts with exactly this combination. A second account with the same combination increases `accounts`.

   | Column | Content |
   |---|---|
   | `registered_week`, `deleted_week` | Mondays, Baku |
   | `was_ready`, `link_shared`, `page_opened`, `first_online_14d`, `retained_w4` | steps 2–6, by the same rule as for live accounts |
   | `accounts` | number of accounts, ≥ 1 |

3. **Not stored:** any id (user, business, row), name, email, phone, slug, address, sector, language, sign-in method, answer to §4.4, number of clients or appointments, amounts, exact dates or times, reason of deletion. The table has no `created_at` on purpose (exception to the convention).
4. In the same transaction `business_slugs.created_at` of all slugs of this business is set to `1970-01-01T00:00:00Z`. This is part of the deletion itself and stands outside the savepoint.
5. **Daily job, 04:00 Asia/Baku**, two separate transactions (SQL in §9). First: delete rows with `deleted_week` earlier than today − 400 days, then write all other rows anew in the order of their columns, so that neither the service marks of the database nor the order of rows repeat the order of deletions. Second: write `created_at = 1970-01-01T00:00:00Z` again to every slug without a business. The counters do not change. A deletion at the same moment is not lost. If the job fails, the next run catches up; `ERROR deleted_account_stats_job_failed`. Reports show 52 weeks, so the retention never changes a shown number.
6. What changes in D-46: the master's data is still deleted at once and cannot be restored; de-identified statistics stay (§6 rule 1). The Privacy Policy must say it before release (§7.2).

### 4.2 The master shared the link

1. Trigger: a tap on «Kopyala» (`method = copy`) or «Paylaş» (`method = share`) on «Online qeyd». The app first copies or opens the share sheet, then sends `POST /v1/me/analytics-events {"type":"link.shared","method":"copy"}` without waiting.
2. The result of the share sheet is not read: a tap does not prove that the link was sent, step 4 shows that.
3. Stored: one `domain_events` row `link.shared`, `properties = {method}`. **Not stored:** the link, the target app, the recipient.
4. Offline, timeout or any error: the button works as before, the master sees nothing, the event is lost. No queue and no retry (D-295).
5. Retention: until the account is deleted, like every event.

### 4.3 The booking page was opened

1. The browser sends `POST /v1/public/masters/{slug}/page-events` with `{"type":"opened"}` or `{"type":"service_selected"}`. The server adds 1 to the counter of this master for today (Baku date by the server clock).
2. **`opened`**: once per master and browser tab, when the booking flow is shown and the tab is visible (a page loaded in the background sends it when it becomes visible). A reload, a language switch, «Back» and `?step=` do not count again. The mark is `sessionStorage` key `sheasy:counted:<slug>`; when storage is not available, a variable in memory.
3. **`service_selected`**: once per master and tab, at the first tap on a service. A service restored after a reload is not a tap.
4. Not counted: «Usta hazırda online qeyd qəbul etmir», the temporary-failure page, 404 (the client could not book) (D-295).
5. **Link previews are not openings.** The signal is sent by the script in the browser, never by the Next.js server and never by the backend on `GET /v1/public/masters/{slug}`. Assumption: WhatsApp, Telegram and Instagram previews read only the HTML. Search robots can run scripts, so the page sends nothing when `navigator.webdriver` is true or the user agent contains (ignoring case) `bot`, `crawl`, `spider`, `preview` or `facebookexternalhit`. The user agent is checked in the browser only.
6. The request has no cookies (`credentials: 'omit'`), no `X-Device-Id` and no body field except `type`. It uses `keepalive`, does not wait and never changes the page. Offline or an error: the signal is lost, no retry.
7. Stored: `booking_page_daily (business_id, day, opened, service_selected)`. **Not stored:** IP or its hash, cookie, visitor or device id, user agent, referrer, language, service id, time of day. Like every public endpoint, the request is rate limited by the IP hash in Redis (60 s, `rl:public:page:{ipHash}`); it is never joined with the counter. The access log writes `ipHash` and the path (with the slug) for every request (observed: `RequestLoggingFilter`); for this endpoint the line is written **without `ipHash`**.
8. Limit: 60 requests / min per IP (`RequestContext.limitIp`, IPv6 by /64), a bucket separate from L6, so counting never takes away page or slot requests. Every request is counted **before** the body and the slug are checked, whatever the answer is (`204`, `400`, `404`), as in `PublicGetLimit`. The number is indicative: when it jumps without a reason, metric 9 of that week is not used, and step 4 is never a reason for a decision about one master.
9. Retention: until the account is deleted (cascade).

### 4.4 «Where did you hear about Sheasy?»

Behaviour and data only. The look, and whether it is a new step or a part of an existing one, is prepared by Aleksandra and chosen by Tural.

1. Asked once, during onboarding, between account creation and Home. Accounts that finished onboarding before the update are not asked.
2. Optional: one tap on «Keç» moves on and sends nothing. If the question shares a screen with other fields, leaving it empty never blocks the main button.
3. One answer from a fixed list, no free text (it could contain names or phones): `master`, `client`, `instagram`, `tiktok`, `search`, `other`.
4. The answer is sent once, when the master leaves the screen forward with an option selected: `POST /v1/me/analytics-events {"type":"referral.answered","source":"master"}`. The app does not wait for it. Offline or an error: onboarding goes on, no message, the answer is lost.
5. «Back» and forward with another option sends a new event; the **latest** event is the answer.
6. If the app is closed before Welcome, onboarding starts again and the question is shown without a selection. The server does not return the earlier answer (an exception to «every step starts from what the server holds», A-onboarding §1). Skipping then keeps the earlier answer.
7. Stored: one `domain_events` row, `properties = {source}`. Not part of the deletion trace. Retention: until the account is deleted.
8. Report: number of accounts per answer, plus «not answered».

| Key | AZ | RU | EN |
|---|---|---|---|
| `onb_source_title` | Sheasy haqqında haradan eşitdiniz? | Откуда вы узнали о Sheasy? | Where did you hear about Sheasy? |
| `onb_source_hint` | Cavab vermək məcburi deyil | Отвечать необязательно | You don't have to answer |
| `onb_source_master` | Başqa usta tövsiyə etdi | Посоветовал другой мастер | Another master recommended it |
| `onb_source_client` | Müştəridən eşitdim | От клиента | From a client |
| `onb_source_instagram` | Instagram | Instagram | Instagram |
| `onb_source_tiktok` | TikTok | TikTok | TikTok |
| `onb_source_search` | İnternetdə axtarışdan | Через поиск в интернете | Internet search |
| `onb_source_other` | Digər | Другое | Other |

«Keç» and «Davam et» use the existing keys `skip` and `onb_continue`. The AZ texts must be read by a native speaker.

How we know it works: share of new accounts with an answer (`referral.answered`), and the share of `master` among answers.

### 4.5 API

| Method | Endpoint | Auth | Success | Errors |
|---|---|---|---|---|
| POST | `/v1/me/analytics-events` | Yes | `204` | `400 VALIDATION_ERROR`, `401 UNAUTHORIZED`, `429 RATE_LIMITED` (30 per user per 60 min, or the common 300 per min) |
| POST | `/v1/public/masters/{slug}/page-events` | No | `204` | `400 VALIDATION_ERROR`, `404 MASTER_NOT_FOUND` (unknown, blocked, deleted, or deleted at this moment; one answer), `429 RATE_LIMITED` |

Validation of `/v1/me/analytics-events` (`details.fields[] = {field, code}`): `type` missing → `{type, required}`; unknown → `{type, enum}`; `link.shared` without `method` → `{method, required}`; `referral.answered` without `source` → `{source, required}`; an unknown value → `enum`, the field of the other type → `format`, on that field. The page endpoint checks `type` the same way. The server accepts only these two types here: a master cannot write `booking.created` or any other event. `business_id` comes only from the token; `properties` are built from the checked values, never copied from the body; the body is not logged. Exact schemas: `specs/api.openapi.yaml` 0.9.3.

## 5. Report views and the read-only login

1. Schema `analytics`, views only. They are the single place of the formulas: the dashboard shows columns and does not calculate metrics itself.

   | View | Row | Columns |
   |---|---|---|
   | `analytics.weekly` | one per week, 52 weeks, zeros included | `week_start`, `is_complete`, `registered`, `deleted`, `active_masters`, `masters_with_online_booking`, `created`, `created_online`, `online_cancelled`, `completed`, `no_show`, `page_opened`, `service_selected`, `online_share_pct`, `no_show_pct`, `online_cancelled_pct`, `opened_to_booking_pct` |
   | `analytics.cohorts` | one per registration week with ≥ 1 account | `registered_week`, `registered`, `ready`, `link_shared`, `page_opened`, `first_online_14d`, `retained_w4` and a `_pct` for each of the last five |
   | `analytics.deletions` | deletion week and last step | `deleted_week`, `last_step` (1–6), `accounts` |
   | `analytics.referral` | one per answer | `source` (six codes or `not_answered`), `accounts` |
   | `analytics.help_list` | one per live master who needs help | `slug`, `reason`, `last_step`, `days_since_registration` |

2. `help_list` (block 4 of the plan), live accounts, not blocked, not team. `silent`: ≥ 3 appointments created 7–14 days ago and none in the last 7 days. `stuck`: no online booking ever and registered from 3 to 28 days ago. Both true → `silent`. Rolling days, not calendar weeks. `last_step = 4` alone is not a reason to contact a master (§4.3 rule 8). Here step 5 means any online booking and step 6 is not used. The time of entering a step is not stored, so «stuck for more than 3 days» of the plan is measured from registration.
3. The slug is the only column about one master; it is needed to find whom to help. No view has names, emails, phones, notes, amounts, client data or ids.
4. The login `sheasy_analytics_ro` can only `SELECT` these five views: no table of schema `public`, no internal view, no membership in other roles (in particular not `pg_read_all_data`), no `CREATEDB`, `CREATEROLE`, `BYPASSRLS`. The protection is these rights. `default_transaction_read_only on` and `statement_timeout 15s` only protect from accidents: the login can switch them off itself. `CONNECTION LIMIT 5`.
5. The views run with the rights of their owner. A SQL function that reads tables runs with the rights of the caller, so formulas must be views, not functions as in the prototype (checked: the login gets `permission denied` through such a function). No `SECURITY DEFINER` functions and no `security_invoker` views.
6. What goes where:

   | Migration (AN-02) | Role script in the repository, run by Qabil on the server |
   |---|---|
   | Schema, views, `week_of`; `REVOKE ALL ON SCHEMA analytics FROM PUBLIC`; no `GRANT` to a role that may not exist | The role without a password in the file; the password goes only to the secret store |
   | | `GRANT USAGE` on the schema and `SELECT` on the five views by name; never `ON ALL TABLES`, no default privileges |
   | | `REVOKE CONNECT, TEMPORARY ON DATABASE … FROM PUBLIC`, then `GRANT CONNECT` to the application, backup and dashboard logins (and `TEMPORARY` to the application if it needs it) |

7. The role script can be run again at any time. Rights are lost when a backup is restored (`--no-acl`) or a view is dropped and created again, so running the script is a step of the restore procedure in `docs/ops/runbook.md` (Qabil, AN-07) and of every release that recreates a view. The answer to a dashboard without access is this script, never wider rights.

## 6. Security requirements (review by Leyla, 2026-12-25)

Review result: the trace is accepted as specified (option A) with three conditions: the nightly rewrite (§4.1 rule 5), honest texts (§7.2), retention 400 days. Details of the review are kept outside the repository.

1. **The trace is de-identified statistics, not anonymous data.** A row has no id, name, contact, address, sector or exact time. While there are few masters, one row can describe one person. No text for masters may say «anonymous» or «cannot be linked».
2. The reserved page address keeps no exact time of registration (§4.1 rule 4), and the trace cannot be matched with other tables by the service marks of the database (§4.1 rule 5).
3. **What else stays after a deletion** (accepted): the reserved page address; the support record of a deletion made by support (`support_actions`, 730 days, engineers only); server logs and encrypted backups, up to 30 days; the message with the deletion code at the email provider (its retention is checked when the provider is chosen).
4. The page address of a live master is shown only in `help_list`, under the conditions of AN-07: not cached on disk, no subscriptions, exports, snapshots or public links, a personal login for every viewer.
5. The promise about the page counter covers the counter only (§4.3 rule 7). Server and hosting logs of other requests exist and no text may deny it.
6. No new third party, SDK or library.

## 7. Effects on other parts

1. **Existing metrics base.** The package changes account deletion (§4.1), creation of appointments (`self_booking`), onboarding (§4.4) and the booking page (§4.3). A failed signal never changes any of them; a failed trace does not stop the deletion (§4.1 rule 1).
2. **Privacy Policy** before release (Q-56). ⚠️ **Drafts for the lawyer; Tural approves the final text with the lawyer.** Today §9 says that everything is removed at once, §5 mentions events «without personal data». The AZ drafts must be read by a native speaker.

   | Place | AZ | RU | EN |
   |---|---|---|---|
   | §5, instead of the events line | Ustaların Sheasy-dən necə istifadə etdiyini sayırıq: qeyd yaradırlarmı və online qeyd alırlarmı, linki paylaşıblarmı, qeyd səhifəsi neçə dəfə açılıb, bizim haqqımızda haradan eşidiblər. Hesab silinənədək bu məlumatlar hesabla bağlıdır. Onların əsasında kimə kömək lazım olduğunu görürük və ustaya yaza bilərik. | Мы считаем, как мастера пользуются Sheasy: создают ли записи и получают ли онлайн-записи, поделились ли ссылкой, сколько раз открыли страницу записи, откуда узнали о нас. До удаления аккаунта эти данные связаны с ним. По ним мы видим, кому нужна помощь, и можем написать мастеру. | We count how masters use Sheasy: whether they create appointments and get online bookings, whether they shared their link, how many times the booking page was opened, where they heard about us. Until the account is deleted, this data is linked to it. It shows us who needs help, and we may write to the master. |
   | §5, page counter | Qeyd səhifəsinin gün ərzində açılma sayı ilə birlikdə ziyarətçinin IP ünvanı, cookie və ya identifikatoru saxlanılmır. | Вместе с числом открытий страницы записи за день не сохраняются IP-адрес, cookie и идентификатор посетителя. | The daily number of page openings is stored without the visitor's IP address, cookie or identifier. |
   | §9, statistics | Hesab silindikdən sonra identifikatorsuz statistika saxlayırıq: qeydiyyat həftəsi, silinmə həftəsi və keçilmiş addımlar (məsələn, «link paylaşılıb»). Orada ad, əlaqə məlumatı, link və hesab nömrəsi yoxdur. Ustalar az olduqda belə bir sətir bir nəfərə aid ola bilər. Onu ən geci 14 aydan sonra silirik. | После удаления аккаунта мы оставляем обезличенную статистику: неделю регистрации, неделю удаления и пройденные шаги (например, «ссылкой поделились»). В ней нет имени, контактов, ссылки и номера аккаунта. Пока мастеров немного, такая строка может относиться к одному человеку. Мы удаляем её не позднее чем через 14 месяцев. | After an account is deleted we keep de-identified statistics: the week of registration, the week of deletion and the steps completed (for example, "link shared"). They contain no name, contacts, link or account number. While there are few masters, such a row may describe one person. We delete it within 14 months. |
   | §9, instead of the current line about the public link text of a deleted account; its last sentence («It is not connected to any of your data») is removed | Səhifənizin ünvanı (sheasy.az/<link>) məşğul qalır və başqasına verilmir. | Адрес вашей страницы (sheasy.az/<ссылка>) остаётся занятым и не передаётся другому человеку. | The address of your page (sheasy.az/<link>) stays reserved and is never given to another person. |
   | §9, support | Hesabı dəstək xidməti silibsə, bu barədə xidməti qeyd (müraciətin nömrəsi, hesabın daxili nömrəsi və vaxt) 2 il saxlanılır. | Если аккаунт удаляла поддержка, служебная запись об этом (номер обращения, внутренний номер аккаунта и время) хранится 2 года. | If support deleted the account, a service record of it (request number, internal account number and time) is kept for 2 years. |

   «14 months» covers 400 days counted from the week of deletion. A changed text needs a new `PRIVACY_POLICY_VERSION` in the backend and in the texts of the app and the site.

   Questions for the lawyer: (1) is the trace allowed when a row describes one person, and what to call it; (2) both retention periods, and must the support record be named; (3) the basis for counting the actions of masters and for writing to them from the help list; (4) does a visitor have to agree to the counter and the mark in the browser; (5) new acceptance of the policy or a notice only, and the registration of the information system (Q-55); (6) how to declare the answer «where did you hear about us» in the store forms.
3. **App Store / Google Play forms** (release-1 §8.2): declare product interaction data for analytics, linked to the user until the account is deleted, no tracking; the answer of §4.4: see the lawyer's question 6.
4. **In-app deletion warning** (`delete_warning`) stays: it lists services, appointments and clients, and that is still true.
5. **Contract tests.** `DomainEventPublisherTest` compares data-models §13 «Catalog R1» with the code, so the two new event types stand in §13a until AN-03 moves them. New paths in OpenAPI do not break `OpenApiContractTest`: operations not implemented yet are ignored.
6. Texts to update with the code: `A-onboarding.md` (AN-05), `W1-booking-page.md` (AN-06), `M-online-booking.md` (AN-04).

## 8. Tasks

Start: after the acceptance of the current build (D-248).

```
AN-01 → Leyla → AN-02 → AN-03 → AN-04, AN-06
                       │       └→ AN-05 (code; design may start now)
                       └→ AN-07 (needs Q-91; real signals after AN-03…AN-06) → Idrak: numbers
```

AN-02 creates all tables and columns, AN-03 writes into them. So AN-03 waits for AN-02 (the backlog has them side by side). Migration numbers are assigned at merge.

### AN-02 Backend: trace, self-booking flag, views, login (Rufat → Leyla → Idrak, M)

Scope: one migration (§9 part 1 plus backfill of `self_booking`), the flag on creation, one-time reset of `created_at` of slugs without a business, the trace in `AccountDeletionService.delete`, the daily job, the views, the role script.

- [ ] Given the control data of §3, when the views are read, then every number equals §2 and §3.
- [ ] When account D is deleted, then `cohorts` of week −8 is the same before and after, and `deletions` shows one account with last step 4.
- [ ] When two accounts with equal weeks and steps are deleted, then there is one trace row with `accounts = 2`; also for two parallel deletions.
- [ ] When a team account is deleted, then no trace row is written.
- [ ] When an account is deleted by support, then the trace is the same as in the app.
- [ ] Given `analytics.account_steps` or the trace table fails (test with a broken view), when the master deletes the account, then `204`: the account, its data and sessions are gone, `created_at` of its slugs is reset, there is no trace row, and the log has one `deleted_account_trace_failed` without user id, business id, slug or email in its message or exception text. The same through support.
- [ ] After a deletion, `created_at` of every slug of the business is `1970-01-01T00:00:00Z`; the slug stays taken and its page answers `404 MASTER_NOT_FOUND`.
- [ ] The columns of `deleted_account_stats` are exactly those of §4.1 rule 2 (schema test).
- [ ] When an appointment is created (manual or online) with the master's own contact phone, then `self_booking = true`; with another phone, without a phone or when the master has no contact phone → `false`.
- [ ] When the client is then deleted, or the client's or master's phone changes, then `self_booking` does not change.
- [ ] Given existing appointments whose client has the master's phone, when the migration runs, then they are `true` and all others `false`.
- [ ] No API response contains `self_booking` or `analytics_excluded`.
- [ ] The job, run on a Monday, deletes a trace row whose `deleted_week` is 58 weeks (406 days) ago and keeps one that is 57 weeks (399 days) ago.
- [ ] Security: given at least two accounts with different steps deleted in separate transactions (one of them by support), when the job has run, then all trace rows carry one and the same service mark of the database, all slugs without a business carry one other mark, and matching `deleted_account_stats` with `business_slugs` and `support_actions` by these marks gives 0 rows. The test shows that before the job the marks of the trace rows differ: because of the savepoint, «0 matches» alone would pass without the job. Every combination and `accounts` is as before. Exact check: Leyla's review, M-1.
- [ ] An account deleted while the job runs, before or after it takes the row, is counted: `accounts` grows by exactly 1; the job and the deletion both succeed.
- [ ] After the migration and after every run of the job, all slugs without a business have `created_at = 1970-01-01T00:00:00Z` and stay taken.
- [ ] `analytics.deletions` shows only the last 52 weeks, like `weekly` and `cohorts`.
- [ ] Security: logged in as `sheasy_analytics_ro`, `SELECT` from each of the five views works; from every table and view of schema `public`, `clients` first, and from the internal views it gives `permission denied`; `INSERT`, `UPDATE`, `DELETE` and `CREATE TABLE` fail. The test goes over all tables, so a future table is covered. The role has no membership in other roles, and no `SECURITY DEFINER` function in our schemas is available to it.
- [ ] Security: running the role script twice gives the same rights; after dropping and creating a view, one more run restores access.
- [ ] Security: no column of the five views is a name, email, phone, note, amount or id; `slug` is only in `help_list`. The role script contains no password.
- [ ] `help_list`: registered 2 days ago without a booking → absent; 4 days ago → `stuck`; 29 days ago → absent; 3 appointments created 10 days ago and none in the last 7 days → `silent`.

### AN-03 Backend: two endpoints (Ilgar → Rufat → Leyla → Idrak, S)

Scope: §4.5, two event types in the catalog (code and data-models §13 together, the size check in the test 12 → 14), counter write. Includes `referral.answered`, because AN-05 has no backend executor.

- [ ] `{"type":"link.shared","method":"copy"}` → `204` and one event with exactly `{"method":"copy"}`, `entity_id` null.
- [ ] `{"type":"referral.answered","source":"tiktok"}` → `204` and one event; two answers → `analytics.referral` counts the later one once.
- [ ] Each invalid body of §4.5 → `400 VALIDATION_ERROR` with the named field and code, no event. `{"type":"booking.created"}` → `400` `{type, enum}`.
- [ ] No token → `401 UNAUTHORIZED`. The 31st request of a user within 60 min → `429 RATE_LIMITED` with `Retry-After`, no event.
- [ ] `{"type":"opened"}` for a known slug → `204`, today's `opened` + 1, `service_selected` unchanged; `service_selected` the other way round. The first request of the day creates the row.
- [ ] 50 parallel requests from different IPs → the counter grows by exactly 50.
- [ ] Baku date: at 19:59:59 UTC the old day, at 20:00:00 UTC the next day.
- [ ] A historical slug counts for the same master. Unknown, blocked or deleted → `404 MASTER_NOT_FOUND`, identical bodies, nothing written. The account deleted in parallel with the first opening of the day → `404 MASTER_NOT_FOUND`, never `500`.
- [ ] Unknown or missing `type` → `400 VALIDATION_ERROR`, nothing written.
- [ ] The 61st request / min from one IP → `429 RATE_LIMITED`, also when all 61 had an unknown slug or an invalid body; two IPv6 addresses of one /64 share the limit; `GET` of the page and slots from this IP still works.
- [ ] `GET /v1/public/masters/{slug}` and `…/slots` never change the counter.
- [ ] Security: after page-event requests neither the database nor the log lines of these requests contain the IP, its hash, cookie, `X-Device-Id` or user agent of the visitor; the Redis key lives ≤ 60 s. Log lines of other endpoints are unchanged.
- [ ] Security: a `businessId` in the body of `/v1/me/analytics-events` changes nothing, the event belongs to the caller; the body is not in the logs.
- [ ] Deleting the account deletes its counters and events.

### AN-04 Mobile: link shared (Yuri → Ivan → Idrak, S)

- [ ] When «Kopyala» is tapped, then the link is in the clipboard, `ob_copied` is shown as today, and one request with `method: copy` is sent.
- [ ] When «Paylaş» is tapped, then the share sheet opens as today and one request with `method: share` is sent, also when the sheet is closed without a choice.
- [ ] Given no network, a timeout, `400`, `429` or `500`, then both buttons work exactly as before: no message, no spinner, no delay, no crash; nothing is sent later.
- [ ] The request starts after the copy or the sheet was started and is not awaited.
- [ ] The request matches the contract check (`openapi_contract.dart`), the mock server knows the endpoint.

### AN-05 Onboarding question (Aleksandra → Tural chooses → Yuri → Ivan → Idrak, S)

- [ ] The six answers and «Keç» are shown in AZ, RU and EN with the texts of §4.4.
- [ ] One tap on «Keç» → next screen, no request.
- [ ] An answer and forward → next screen at once and one request `referral.answered` with the code; no waiting.
- [ ] No network or an error → onboarding continues without a message.
- [ ] Back, another answer, forward → a second event with the new code.
- [ ] A master who finished onboarding never sees the question; after an interrupted onboarding it is shown again without a selection.
- [ ] Text scale 2.0, 320 pt width, light and dark: nothing is cut, targets ≥ 44 pt, the selected option is announced by the screen reader.

### AN-06 Web: page openings (Fidan → Leyla → Idrak, S)

- [ ] Opening a bookable page in a browser → one `opened`. Reload, language switch, Back, Forward, `?step=2` in the same tab → no more. A new tab → one more.
- [ ] First tap on a service → one `service_selected`; another service or a restored one → no more.
- [ ] An HTTP request of the page without scripts, with the user agents of WhatsApp, TelegramBot and facebookexternalhit → the counter does not change. Checked once with a real link sent in WhatsApp.
- [ ] A browser with `navigator.webdriver` or a user agent from §4.3 rule 5 → nothing is sent.
- [ ] «Unavailable», temporary failure and 404 pages → nothing is sent.
- [ ] A tab opened in the background → `opened` is sent only when it becomes visible.
- [ ] The endpoint is blocked, slow or answers `404`, `429`, `500` → the client books as before, nothing in the page changes.
- [ ] An old slug → after the redirect one `opened`, for the current slug.
- [ ] Security: the request carries no cookie, no `X-Device-Id`, no name or phone, and the body has only `type`. No third-party script; CSP is unchanged.

### AN-07 Dashboard (Qabil → Leyla → Idrak, M)

The tool is not chosen here: Q-91, Nigar confirms it with Tural at the start. Before that Qabil checks memory and the connection to the production database (the plan says it was not checked).

One screen, data only from the five views through `sheasy_analytics_ro`:

| Block | Shows | View |
|---|---|---|
| 1 Are we growing? | metric 1 for the last finished week and the current one, goal 100, line for 12 weeks | `weekly` |
| 2 Masters | active, new, deleted with the last step | `weekly`, `deletions` |
| 3 Habit | metric 6, line for 12 weeks | `weekly` |
| 4 Where do we lose masters? | steps 1–5 by registration week; answers of §4.4 | `cohorts`, `referral` |
| 5 Do masters stay? | metric 5 by registration week | `cohorts` |
| 6 Whom to help today? | list | `help_list` |
| 7 Is it good for clients? | metrics 7, 8, 9 | `weekly` |

- [ ] On the control data every number on the screen equals §2 and §3 (Idrak, by hand).
- [ ] The current week is marked as not finished; an immature cohort shows «—», not 0.
- [ ] With 29 registered accounts there are only counts «n of m», with 30 also percent.
- [ ] Tural opens the screen by one link; the page shows the time of the data.
- [ ] The dashboard has no other database login; its queries read only schema `analytics`.
- [ ] Security (Leyla): the connection is encrypted with a check of the server certificate (`sslmode=verify-full`), the password is not in the repository, the screen is not open to the internet. The database is reachable only from where it is needed, if the hosting allows it.
- [ ] Security (Leyla, §6 rule 4): results of `help_list` are not cached on disk; no subscriptions, exports, snapshots or public links; every viewer has a personal login to the dashboard.
- [ ] After the first finished week its totals are in the file in the shared project folder and equal the dashboard; the repository, its pull requests and issues contain no real figures of the dashboard and no screenshots of it (§1 rule 10). The control data of §3 is invented and may stay.
- [ ] The restore procedure in `docs/ops/runbook.md` includes the role script.

### ✅ Coverage

| Rules | Checked in |
|---|---|
| §1, §2, §3, §4.1, §5 | AN-02, AN-07 |
| §4.2 | AN-03, AN-04 |
| §4.3 | AN-03, AN-06 |
| §4.4 | AN-03, AN-05 |

### 🚫 Out of Scope

- Analytics for masters (release 2); own admin panel; Amplitude, PostHog or any third-party counter.
- Recognising visitors, sources of traffic, screen-by-screen behaviour in the app.
- Reason of account deletion; a queue of unsent signals.
- Automatic weekly snapshots of totals and publishing any figures (P3), filter by sector and weeks 1–8 of retention (P6).
- Protection of the page counter beyond the limit of §4.3 rule 8.

### ⚠️ Discrepancies

| # | Where | What | Chosen |
|---|---|---|---|
| 1 | D-245 and the plan vs the prototype | The text counts a master to whom a client booked; the prototype leaves out cancelled bookings in the main metric but counts them in «first booking» | Count everywhere: Tural's answer of 2026-12-25 (D-298; Q-95, T1) |
| 2 | Plan vs plan | «Active: 3 bookings in 7 days» and the prototype's rolling 7 days vs «week starts on Monday» | Calendar week (P1) |
| 3 | Plan, dashboard scheme | Filter by sector, but the trace of D-246 has no sector, so filtered cohorts would lose deleted accounts | No filter in release 1 (P6) |
| 4 | Plan, dashboard scheme | Retention for weeks 1–8, metric and trace only week 4 | Week 4 (P6) |
| 5 | Plan and AN-02 «no names» vs the plan's «page address» in the help list | A slug is often a name | Slug only in `help_list`, agreed by Leyla (P7) |
| 6 | Backlog | AN-05 has no backend executor; AN-03 does not depend on AN-02 | Both events in AN-03; AN-03 after AN-02 (P10) |
| 7 | release-1 §6.19 vs data-models §13 | «10 event types», in fact 12 | Corrected in §6.19 |
| 8 | release-1 §3.2 | «Client deletion» is still listed as out of scope, CLIENT-02 is built | Corrected in §3.2 |
| 9 | Privacy Policy §9, §5 | Do not mention the trace and the page counter | §7.2 |
| 10 | release-1 §10.3 Q-70 | «No client-side events, deleted with the account» | Superseded by D-246, marked there |

### Questions

**Answered by Tural**

- **T1 (Q-95) — answered on 2026-12-25: yes, it counts (D-298).** An online booking that the master later cancelled counts for the goal «100 masters»: the client did book, it is the wording of D-245, and a past week does not change when a booking is cancelled later. The option not chosen: do not count (stricter; the number is lower and changes backwards). Control data: 2 with the chosen option, 1 with the other.

Open elsewhere: Q-91 (dashboard tool, at the start of AN-07); the look of the onboarding question (AN-05, after Aleksandra's variants); texts of §7.2 (lawyer, Tural).

**Closed by the PO** (D-295; P7, P9 and the review findings: D-296)

| # | Question | Decision |
|---|---|---|
| P1 | Week of «active» | Calendar week |
| P2 | Self-booking after client deletion | Option A of §1.1, `self_booking` |
| P3 | Past weekly totals shrink after an account deletion | Accepted; the PO keeps the totals of finished weeks in the shared project folder, not in the repository; publishing them is Tural's decision, not published for now (D-304) |
| P4 | What is an opening | Once per tab, only a page that can be booked |
| P5 | Signal without network | Lost, no queue |
| P6 | Sector filter, retention of weeks 1–8 | Later |
| P7 | Page address in the help list | Shown, only in `help_list`, with the conditions of §6 rule 4 |
| P8 | Testers of the Google Play closed test | Counted; excluded are only team and store-review accounts |
| P9 | Retention of the trace | 400 days |
| P10 | Order of the backend work | As in §8: AN-03 after AN-02, both app events in AN-03 |
| P11 | Answers and texts | As in §4.4 |
| R1 | Trace and other tables | Nightly rewrite, §4.1 rule 5 |
| R2 | A failure of the trace | The deletion always completes, §4.1 rule 1 |
| R3 | Policy texts | «De-identified», not «anonymous», §7.2 |

## 9. Reference SQL

For the formulas, not a ready migration: constraint names, code and tests are Rufat's. Checked on PostgreSQL 16 with V1–V10 and the control data.

Part 1, tables, and part 2, views:

```sql
-- part 1
ALTER TABLE appointments ADD COLUMN self_booking boolean NOT NULL DEFAULT false;
ALTER TABLE businesses ADD COLUMN analytics_excluded boolean NOT NULL DEFAULT false;
CREATE TABLE booking_page_daily (
    business_id uuid NOT NULL REFERENCES businesses (id) ON DELETE CASCADE,
    day date NOT NULL,
    opened integer NOT NULL DEFAULT 0 CHECK (opened >= 0),
    service_selected integer NOT NULL DEFAULT 0 CHECK (service_selected >= 0),
    PRIMARY KEY (business_id, day));
CREATE TABLE deleted_account_stats (
    registered_week date NOT NULL CHECK (extract(isodow FROM registered_week) = 1),
    deleted_week    date NOT NULL CHECK (extract(isodow FROM deleted_week) = 1),
    was_ready boolean NOT NULL, link_shared boolean NOT NULL, page_opened boolean NOT NULL,
    first_online_14d boolean NOT NULL, retained_w4 boolean NOT NULL,
    accounts integer NOT NULL DEFAULT 1 CHECK (accounts >= 1),
    PRIMARY KEY (registered_week, deleted_week, was_ready, link_shared, page_opened, first_online_14d, retained_w4),
    CHECK (deleted_week >= registered_week));

-- part 2
CREATE SCHEMA analytics;
REVOKE ALL ON SCHEMA analytics FROM PUBLIC;
CREATE FUNCTION analytics.week_of(t timestamptz) RETURNS date LANGUAGE sql STABLE AS
$$ SELECT date_trunc('week', t AT TIME ZONE 'Asia/Baku')::date $$;

-- internal (not granted): one row per live account; the deletion copies its flags from here
CREATE VIEW analytics.account_steps AS
SELECT b.id AS business_id, b.slug, b.created_at AS registered_at, analytics.week_of(b.created_at) AS registered_week,
    b.display_name IS NOT NULL AND b.contact_phone IS NOT NULL AND b.booking_enabled AND b.blocked_at IS NULL
        AND EXISTS (SELECT 1 FROM services s WHERE s.business_id = b.id AND s.is_active AND s.public_visible AND s.deleted_at IS NULL)
        AND EXISTS (SELECT 1 FROM working_days w WHERE w.business_id = b.id) AS was_ready,
    EXISTS (SELECT 1 FROM domain_events e WHERE e.business_id = b.id AND e.event_type = 'link.shared') AS link_shared,
    EXISTS (SELECT 1 FROM booking_page_daily p WHERE p.business_id = b.id AND p.opened > 0) AS page_opened,
    EXISTS (SELECT 1 FROM appointments a WHERE a.business_id = b.id AND a.source = 'online' AND NOT a.self_booking
        AND a.created_at < b.created_at + interval '14 days') AS first_online_14d,
    b.created_at + interval '28 days' <= now() AND (SELECT count(*) FROM appointments a WHERE a.business_id = b.id AND NOT a.self_booking
        AND a.created_at >= b.created_at + interval '21 days' AND a.created_at < b.created_at + interval '28 days') >= 3 AS retained_w4
FROM businesses b WHERE NOT b.analytics_excluded;

-- internal: live + deleted accounts, the same flags
CREATE VIEW analytics.all_accounts AS
SELECT registered_week, NULL::date AS deleted_week, was_ready, link_shared, page_opened, first_online_14d, retained_w4, 1 AS accounts
FROM analytics.account_steps
UNION ALL SELECT registered_week, deleted_week, was_ready, link_shared, page_opened, first_online_14d, retained_w4, accounts
FROM deleted_account_stats;

CREATE VIEW analytics.weekly WITH (security_barrier) AS
WITH weeks AS (
    SELECT g::date AS week_start, g::date::timestamp AT TIME ZONE 'Asia/Baku' AS t0, (g::date + 7)::timestamp AT TIME ZONE 'Asia/Baku' AS t1
    FROM generate_series(analytics.week_of(now()) - 51 * 7, analytics.week_of(now()), interval '7 days') g),
appt AS (SELECT a.* FROM appointments a JOIN businesses b ON b.id = a.business_id
    WHERE NOT a.self_booking AND NOT b.analytics_excluded),
n AS (SELECT w.week_start, w.t1 <= now() AS is_complete,
    (SELECT coalesce(sum(accounts), 0) FROM analytics.all_accounts x WHERE x.registered_week = w.week_start) AS registered,
    (SELECT coalesce(sum(accounts), 0) FROM analytics.all_accounts x WHERE x.deleted_week = w.week_start) AS deleted,
    (SELECT count(*) FROM (SELECT 1 FROM appt WHERE created_at >= t0 AND created_at < t1 GROUP BY business_id HAVING count(*) >= 3) x) AS active_masters,
    c.*, d.*, p.*
  FROM weeks w
  CROSS JOIN LATERAL (SELECT count(DISTINCT business_id) FILTER (WHERE source = 'online') AS masters_with_online_booking,
        count(*) AS created, count(*) FILTER (WHERE source = 'online') AS created_online,
        count(*) FILTER (WHERE source = 'online' AND status = 'cancelled') AS online_cancelled
      FROM appt WHERE created_at >= t0 AND created_at < t1) c
  CROSS JOIN LATERAL (SELECT count(*) FILTER (WHERE status = 'completed') AS completed, count(*) FILTER (WHERE status = 'no_show') AS no_show
      FROM appt WHERE starts_at >= t0 AND starts_at < t1) d
  CROSS JOIN LATERAL (SELECT coalesce(sum(opened), 0) AS page_opened, coalesce(sum(service_selected), 0) AS service_selected
      FROM booking_page_daily q JOIN businesses b ON b.id = q.business_id
      WHERE NOT b.analytics_excluded AND q.day >= w.week_start AND q.day < w.week_start + 7) p)
SELECT *, round(100.0 * created_online / nullif(created, 0), 1) AS online_share_pct,
    round(100.0 * no_show / nullif(completed + no_show, 0), 1) AS no_show_pct,
    round(100.0 * online_cancelled / nullif(created_online, 0), 1) AS online_cancelled_pct,
    round(100.0 * created_online / nullif(page_opened, 0), 1) AS opened_to_booking_pct
FROM n;

CREATE VIEW analytics.cohorts WITH (security_barrier) AS
WITH c AS (SELECT registered_week, sum(accounts) AS registered,
    coalesce(sum(accounts) FILTER (WHERE was_ready), 0) AS ready,
    coalesce(sum(accounts) FILTER (WHERE link_shared), 0) AS link_shared,
    coalesce(sum(accounts) FILTER (WHERE page_opened), 0) AS page_opened,
    CASE WHEN (registered_week + 21)::timestamp AT TIME ZONE 'Asia/Baku' <= now()
        THEN coalesce(sum(accounts) FILTER (WHERE first_online_14d), 0) END AS first_online_14d,
    CASE WHEN (registered_week + 35)::timestamp AT TIME ZONE 'Asia/Baku' <= now()
        THEN coalesce(sum(accounts) FILTER (WHERE retained_w4), 0) END AS retained_w4
  FROM analytics.all_accounts WHERE registered_week >= analytics.week_of(now()) - 51 * 7 GROUP BY registered_week)
SELECT *, round(100.0 * ready / registered, 1) AS ready_pct, round(100.0 * link_shared / registered, 1) AS link_shared_pct,
    round(100.0 * page_opened / registered, 1) AS page_opened_pct, round(100.0 * first_online_14d / registered, 1) AS first_online_14d_pct,
    round(100.0 * retained_w4 / registered, 1) AS retained_w4_pct FROM c;

CREATE VIEW analytics.deletions WITH (security_barrier) AS
SELECT deleted_week, CASE WHEN retained_w4 THEN 6 WHEN first_online_14d THEN 5 WHEN page_opened THEN 4
    WHEN link_shared THEN 3 WHEN was_ready THEN 2 ELSE 1 END AS last_step, sum(accounts) AS accounts
FROM deleted_account_stats WHERE deleted_week >= analytics.week_of(now()) - 51 * 7 GROUP BY 1, 2;

CREATE VIEW analytics.referral WITH (security_barrier) AS
SELECT coalesce(r.source, 'not_answered') AS source, count(*) AS accounts
FROM businesses b LEFT JOIN LATERAL (SELECT e.properties ->> 'source' AS source FROM domain_events e
    WHERE e.business_id = b.id AND e.event_type = 'referral.answered' ORDER BY e.occurred_at DESC, e.id LIMIT 1) r ON true
WHERE NOT b.analytics_excluded GROUP BY 1;

CREATE VIEW analytics.help_list WITH (security_barrier) AS
WITH s AS (SELECT a.*, b.blocked_at,
    EXISTS (SELECT 1 FROM appointments x WHERE x.business_id = a.business_id AND x.source = 'online' AND NOT x.self_booking) AS any_online,
    (SELECT count(*) FROM appointments x WHERE x.business_id = a.business_id AND NOT x.self_booking
        AND x.created_at >= now() - interval '7 days') AS last7,
    (SELECT count(*) FROM appointments x WHERE x.business_id = a.business_id AND NOT x.self_booking
        AND x.created_at >= now() - interval '14 days' AND x.created_at < now() - interval '7 days') AS prev7
  FROM analytics.account_steps a JOIN businesses b ON b.id = a.business_id)
SELECT slug, CASE WHEN prev7 >= 3 AND last7 = 0 THEN 'silent' ELSE 'stuck' END AS reason,
    CASE WHEN any_online THEN 5 WHEN page_opened THEN 4 WHEN link_shared THEN 3 WHEN was_ready THEN 2 ELSE 1 END AS last_step,
    floor(extract(epoch FROM now() - registered_at) / 86400)::int AS days_since_registration
FROM s WHERE blocked_at IS NULL AND ((prev7 >= 3 AND last7 = 0)
    OR (NOT any_online AND registered_at <= now() - interval '3 days' AND registered_at > now() - interval '28 days'));
```

Backfill (in the migration):

```sql
UPDATE appointments a SET self_booking = true FROM clients c, businesses b
WHERE c.id = a.client_id AND b.id = a.business_id AND c.phone_number = b.contact_phone;
UPDATE business_slugs SET created_at = 'epoch' WHERE business_id IS NULL;
```

Trace, in `AccountDeletionService.delete` after the lock, before `DELETE FROM businesses`:

```sql
UPDATE business_slugs SET created_at = 'epoch' WHERE business_id = :businessId;
SAVEPOINT trace; -- any error up to RELEASE: ROLLBACK TO SAVEPOINT trace, log, go on with the deletion
INSERT INTO deleted_account_stats (registered_week, deleted_week, was_ready, link_shared, page_opened, first_online_14d, retained_w4)
SELECT registered_week, analytics.week_of(now()), was_ready, link_shared, page_opened, first_online_14d, retained_w4
FROM analytics.account_steps WHERE business_id = :businessId
ON CONFLICT ON CONSTRAINT deleted_account_stats_pkey DO UPDATE SET accounts = deleted_account_stats.accounts + 1;
RELEASE SAVEPOINT trace;
```

Daily job, two transactions:

```sql
BEGIN;
DELETE FROM deleted_account_stats WHERE deleted_week < (now() AT TIME ZONE 'Asia/Baku')::date - 400;
WITH d AS (DELETE FROM deleted_account_stats RETURNING *)
INSERT INTO deleted_account_stats SELECT * FROM d
ORDER BY registered_week, deleted_week, was_ready, link_shared, page_opened, first_online_14d, retained_w4;
COMMIT;
BEGIN;
UPDATE business_slugs SET created_at = 'epoch' WHERE business_id IS NULL;
COMMIT;
```

Role script (shape; `sheasy` stands for the application login, the backup login is granted the same way):

```sql
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'sheasy_analytics_ro') THEN CREATE ROLE sheasy_analytics_ro; END IF;
END $$;
ALTER ROLE sheasy_analytics_ro LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS CONNECTION LIMIT 5;
ALTER ROLE sheasy_analytics_ro SET default_transaction_read_only = on;
ALTER ROLE sheasy_analytics_ro SET statement_timeout = '15s';
DO $$ BEGIN
    EXECUTE format('REVOKE CONNECT, TEMPORARY ON DATABASE %I FROM PUBLIC', current_database());
    EXECUTE format('GRANT CONNECT, TEMPORARY ON DATABASE %I TO sheasy', current_database());
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO sheasy_analytics_ro', current_database());
END $$;
GRANT USAGE ON SCHEMA analytics TO sheasy_analytics_ro;
GRANT SELECT ON analytics.weekly, analytics.cohorts, analytics.deletions, analytics.referral, analytics.help_list TO sheasy_analytics_ro;
```
