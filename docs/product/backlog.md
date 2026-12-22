# Бэклог Sheasy

Ведёт PO. Приоритеты утверждает Tural.

Статусы: `todo` · `analysis` · `design` · `in-progress` · `review` · `done` · `blocked`
Приоритеты: **P0** — блокирует всё остальное · **P1** — MVP · **P2** — после MVP

## E0 — Возобновление проекта (P0)

| ID | Задача | Владелец | Статус |
|---|---|---|---|
| E0-01 | Настроить команду агентов, CLAUDE.md, продуктовые файлы; имена и характеры агентов (D-18) | Nigar | done |
| E0-02 | Перенести design handoff из старого аккаунта | PO | done |
| E0-03 | Найти Flutter-проект и свести в `main` (Q-01): код был в ветке `develop`, слит 28.11.2026 | PO | done |
| E0-04 | Аудит Flutter-кода: что сделано, соответствие спеке и решениям | flutter-dev + qa | obsolete (экраны пересобраны в UI-20…UI-32) |
| E0-05 | Аудит Figma: статус экранов, маппинг Figma → экран → задача (Q-03) — `docs/design/figma-audit.md` | Aleksandra | done |
| E0-06 | Закрыть противоречия Q-04…Q-11 с Tural | PO + system-analyst | obsolete (Q-04 → R2, Q-06 неактуален) |
| E0-07 | Обновить PRD, Flutter Spec, Design brief под решения D-05…D-09 | system-analyst | todo, P2: синхронизировать PRD/ROADMAP/Flutter Spec с D-25…D-120 |
| E0-08 | Заполнить дизайн-токены по D-26, D-27 (Q-16) — `packages/design-tokens/tokens.json`, `docs/design/tokens.md` | Aleksandra | done |
| MOB-06 | Привести код к токенам: T-01…T-26 из `docs/design/tokens.md` (единый источник цветов, один градиент, primary `#1A56DB`, Inter локально, без хардкода цветов в `features/**`) | Ivan → Yuri | todo (шрифты сделаны в MOB-12 #157; осталось убрать `Color(0x…)` из 9 файлов `features/`) |
| E0-09 | Перепланировать дорожную карту под этап Free (Q-12, Q-24, D-25) | Nigar + Tural | obsolete (план R1, D-28…D-33) |

## R1 — Первый релиз (P0, D-28…D-33)

Цель: 100 мастеров. Состав: auth, услуги, рабочие часы, календарь, публичная ссылка для онлайн-записи (автоподтверждение), клиенты из записей, push мастеру о новой записи.

| ID | Задача | Владелец | Статус |
|---|---|---|---|
| R1-01 | Спецификация релиза — `specs/release-1.md`, 27 задач в `specs/tasks/R1/` | Sergei | done |
| R1-02 | Ревью безопасности спецификации R1 (D-48) | Leyla | done |
| R1-03 | Backend: auth, профиль, услуги, рабочие часы, записи, свободные слоты, публичная запись, клиенты, push | Rufat / Ilgar | done (весь backend R1 слит; Google/Apple — AUTH-02) |
| R1-04 | Web: страница записи `sheasy.app/<мастер>` | Fidan | done (UI-10) |
| R1-05 | Mobile: интеграция с API, услуги и часы, ссылка «поделиться», push | Ivan / Yuri | done, кроме push → UI-29 |
| UI-29 | Mobile: push-уведомления (регистрация устройства `POST /v1/devices`, `firebase_messaging`), включает TECH-24 — спека `specs/tasks/R1/UI-29-mobile-push.md` | Ivan → Leyla → Idrak | blocked (нужен проект Firebase — решение Tural, бесплатно) |
| WEB-01 | Web: страницы `/legal/privacy` и `/legal/terms` (сейчас ссылки в форме записи и футере дают 404), тексты из FB-02, пометка «Layihə» до юриста | Fidan → Idrak | review (#162, Idrak ✅; в приёмке 22.12) |
| MAC-01 | Один проход на Mac: снять golden-эталоны (Home, формы, график, FB-02/FB-04 и др. из QA-01, TECH-30/32/33/38/40) | Nigar (на Mac Tural, вместе с «запусти») | todo |
| OPS-01 | Runbook эксплуатации без облака: секреты, ротация ключей (TECH-20 F-5), чеклист дня деплоя, бэкапы | Qabil → Leyla | done (#165, #168) |
| SUP-05 | Инструкция поддержки `docs/ops/support-runbook.md` (SUP-01, SUP-04, части SUP-02/03) | Sergei → Leyla | in-progress |
| R1-06 | Окружения, деплой backend и web, CI — локальное окружение и CI done (#18); облако — в конце (D-39); добавить в чеклист TLS до БД/Redis и поведение health при недоступном Redis; WAF/лимит перед web (Leyla F-1 BOOKING-01), ротация `WEB_INTERNAL_KEY` в runbook, проверить CDN перед API и IPv6; `FCM_CREDENTIALS` по Leyla F-2 NOTIFY-02 (проект и ключ на окружение, свой service account с минимальной ролью `cloudmessaging.messages.create`, только в секретах, ротация 90 дней и при утечке, алерт на всплеск `push_failed`) | Qabil | in-progress |
| R1-03a | AUTH-00 фундамент backend — PR #19 | Rufat | done |
| TECH-01 | Spring Boot 4.1.3 + сканер зависимостей в CI (D-52) — PR #24; сканеру нужен `NVD_API_KEY` от Tural | Rufat + Qabil | done |
| TECH-02 | Бэклог Idrak по AUTH-00 (11 пунктов, `docs/qa/AUTH-00-qa.md`) и мелочи Leyla (IPv6 /64, typ/aud, sha256 wrapper, проверки RequiredConfigGuard) — по ходу AUTH-01/BOOKING | Rufat / Ilgar | todo: Idrak сверить по пунктам, вероятно почти всё сделано |
| R1-07 | Регресс и чеклист приёмки релиза | Idrak | todo |
| R1-08 | Закрытый тест Google Play: ≥12 тестеров × 14 дней (D-64) | Nigar + Tural | todo |
| SUP-01 | Инструкция поддержки: проверка личности для смены почты и удаления (F-09) | Nigar → Leyla | todo |
| CI-02 | backend-ci запускать и при изменении `specs/api.openapi.yaml` (после #26 main стал красным) | Rufat | done |
| PROFILE-06 | Схема «бизнес» + участники + entitlements + события — PR #27 | Rufat | done |
| AUTH-01 | Вход по коду на почту, сессии, выход — PR #29 (D-67) | Rufat | done |
| PROFILE-03 | Недельный график с перерывами `GET/PUT /v1/me/working-hours` — PR #31 (D-69) | Ilgar → Rufat → Idrak | done |
| PROFILE-01 | `GET /v1/me`, профиль, онбординг, `bookingReadiness` — PR #33 (slug-шов до PROFILE-02) | Ilgar → Rufat → Leyla → Idrak | done |
| SERVICE-01 | Услуги CRUD — PR #50 | Ilgar → Rufat → Idrak | done |
| CLIENT-01 | Клиенты — PR #52 | Ilgar → Rufat → Leyla → Idrak | done |
| APPT-01 | Записи (ручные) — PR #56 (D-73) | Ilgar → Rufat → Leyla → Idrak | done |
| PROFILE-02 | Slug: автогенерация из имени, смена ссылки, защита бренда — PR #59 (D-75, D-77) | Rufat → Leyla → Idrak | done |
| PROFILE-05 | Выходные дни и конфликты графика — PR #64 (3 AC перенесены в BOOKING-01/02) | Rufat → Leyla → Idrak | done |
| TECH-17 | Бренды в отображаемом имени мастера на публичной странице («Kapital Bank», «Sheasy Support») — главный канал подмены, правило slug его не закрывает (Leyla TECH-15). Решить подход (запрет, пометка, ручная модерация) до публичного запуска / UI-10 | Leyla → Sergei → Rufat | done (#161) |
| TECH-16 | Бэклог Idrak по PROFILE-05 (`docs/qa/PROFILE-05-qa.md`): Sergei — PATCH `endDate < today` (разрешить явно или `end_in_past`), граница `from ≤ today+365` в спеке и OpenAPI, ссылка на OpenAPI 0.5.0; Ivan — счётчик `label` в code points; Rufat — тесты на реальных часах около полуночи; Aleksandra — подсказка «сначала заполните график» в UI-31 | Sergei / Ivan / Rufat / Aleksandra | in progress (mobile: длина метки в code points — #193, ждёт приёмки; Rufat — тесты у полуночи; Aleksandra — подсказка UI-31) |
| TECH-15 | D-78: бренд-токены по словам ссылки вместо всей строки; тесты на ложные срабатывания (`lash-easy`, `ayshe-asya`, `sabir-payizova`) и на подмену; обновить SECURITY.md «Public slug». После PROFILE-05, до первого мастера | Rufat → Leyla → Idrak | done |
| BOOKING-01 | Публичный профиль мастера и свободные слоты `/v1/public/masters/{slug}` — PR #70 | Rufat → Leyla → Idrak | done |
| BOOKING-02 | Онлайн-запись клиента `POST /v1/public/masters/{slug}/bookings` (+ D-80) — PR #74 | Rufat → Leyla → Idrak | done |
| NOTIFY-01 | Регистрация устройства для push — PR #77 | Ilgar → Rufat → Leyla → Idrak | done |
| NOTIFY-02 | Push мастеру о новой онлайн-записи (FCM, заглушка до аккаунта Firebase) — PR #80 (D-82) | Rufat → Leyla → Idrak | done |
| TECH-25 | Бэклог Idrak по NOTIFY-02 (`docs/qa/NOTIFY-02-qa.md`): Rufat — «сегодня/завтра» пересчитывать на каждой попытке (ретрай после полуночи); Sergei/Rufat — метка дедупа ставится до отправки, после `push_failed` повторное событие push не пошлёт — решить; Sergei — p95 «до FCM» и «до устройства» в одном месте, длина в code points (составные эмодзи) | Rufat / Sergei | todo, вместе с UI-29 |
| TECH-26 | Хвосты AUTH-04 (ревью Rufat, Leyla, Idrak): Sergei — правило 4 спеки привести к коду (удаляется `rt:user:{id}`, хэши `rt:{hash}` истекают по TTL); Rufat — решить fail-open rate limit logout-all при падении Redis (сейчас лимит до записи в БД); задержки ретраев Redis в конфиг (тесты спят ~2,6 с); тесты на правило 5 (повтор в ту же секунду) и тело запроса; учесть чтение `tokens_valid_after` из БД на каждом refresh под нагрузкой | Sergei / Rufat / Idrak | todo |
| TECH-24 | Бэклог Idrak по NOTIFY-01 (`docs/qa/NOTIFY-01-qa.md`): Ivan (UI-29) — после повторного входа снова вызывать `POST /v1/devices` (reuse удаляет все устройства), `platform` в нижнем регистре; Sergei — длина в code points в спеке | Ivan / Sergei | → UI-29 |
| TECH-21 | D-81: в `PersonName.normalize` типографский апостроф `’`/`ʼ` → `'` (iPhone Smart Punctuation, «O’Neil» → 400). Тест — PR #83 | Ilgar → Rufat | done |
| AUTH-04 | Выйти на всех устройствах (`POST /v1/auth/logout-all`) | Ilgar → Rufat → Leyla → Idrak | done (#85) |
| AUTH-03 | Смена email кодами со старого и нового адреса (`/v1/me/email/*`), D-84 | Ilgar → Rufat → Leyla → Idrak | done (#89) |
| AUTH-02 | Вход через Google/Apple — ждёт аккаунтов разработчика (Tural). Включает Apple-часть удаления аккаунта (D-85, условие App Store) и AC C6/C7 из AUTH-03: после смены email Google/Apple-вход попадает в тот же аккаунт | Rufat → Leyla → Idrak | blocked |
| TECH-27 | Хвосты AUTH-03: Sergei — release-1 §6.20 и sequence-диаграмма (rotate → revokeAll + issue, D-84), в правиле 13 описать ретрай `issue`; Idrak — тесты: отказы по правилам 2–3 считаются в `OTP_USER_DAILY`, access C → 401 в C4; Rufat (по желанию) — `restore` шага 1 при сбое Redis после отправки письма, рефактор `startSignIn` на `claimSend`/`send` | Sergei / Idrak / Rufat | todo |
| PROFILE-04 | Удаление аккаунта по коду с почты (`POST /v1/me/deletion-code`, `DELETE /v1/me`); Apple-часть — в AUTH-02 (D-85) | Rufat → Leyla → Idrak | done (#91) |
| TECH-28 | Хвосты PROFILE-04: Rufat — удалять `slugchk:{userId}` и live-challenge смены email при удалении; Sergei — правило 5 под код (только `rt:user`, 204 при сбое Redis); SUP-03 — строка в Privacy Policy о бессрочном slug | Rufat / Sergei / Nigar | in progress (`slugchk` при удалении — #192; live-challenge смены email — принятый риск, SECURITY.md; Sergei — правило 5 PROFILE-04; Nigar — Privacy Policy) |
| DEV-01 | Локальный почтовый ящик Mailpit для приёмки (`./scripts/run-backend-local.sh`, письма на `localhost:8025`) | Rufat → Leyla → Idrak | done (#93) |
| TECH-29 | Хвосты DEV-01: понятная ошибка в скрипте без `POSTGRES_PASSWORD` и кавычки в `.env`; закрепить образ Mailpit по digest; тест, что `dev,mailpit` выбирает `MailpitEmailSender`; `docs/infra/local-dev.md` — `set -a` с пустыми значениями перекрывает dev-дефолты (Qabil) | Rufat / Qabil | todo |
| MOB-07 | Android-платформа в `apps/mobile/android` (Gradle, `applicationId az.sheasy.app`, D-86) + `allowBackup=false`, `dataExtractionRules`, проверка `apk --release` в CI; убрать из git `android/local.properties` (Idrak); iOS bundle ID → `az.sheasy.app`; адаптивная Android-иконка из FB-01 (#140); FB-06 AC-S1 — в merged manifest нет `READ_CONTACTS` | Ivan → Leyla | done (#154); адаптивная Android-иконка вынесена в MOB-11 (после FB-01 #140) |
| MOB-08 | `pubspec.lock` не содержит `timezone` (UI-20): у разработчика с Flutter один раз `flutter pub get`, закоммитить lock; в Mobile CI `flutter pub get --enforce-lockfile` (Leyla, до беты) | Ivan / Qabil | done (#154) |
| MOB-11 | Хвосты MOB-07 (Idrak, Leyla): адаптивная Android-иконка и сплэш после FB-01 #140; CI-проверка `targetSdkVersion` ≥ 36 (требование Google Play с 31.08.2026); Android-вариант `release-no-mocks`; sha256 Gradle wrapper; до загрузки в Play — upload key + Play App Signing (нужен аккаунт Google Play Tural); физический Android — через `adb reverse` (D-117) | Ivan / Qabil / Leyla | todo |
| MOB-12 | Шрифты Inter и Bricolage Grotesque лежат в приложении, загрузка из Google выключена (часть MOB-06 / T-токенов «Inter локально») | Yuri → Nigar | done (#157) |
| UI-20 | Mobile: API-клиент, безопасная сессия, маппинг ошибок (D-87); Android и lock — MOB-07/08. В UI-21: без токенов открывать вход без «Sessiyanın vaxtı bitib» (Idrak) | Ivan → Leyla → Idrak | done (#95) |
| DOC-03 | release-1 §9: новые ключи из A2-sign-in (`auth_slogan`, `email_label`, `email_placeholder`, `retry_in`, `err_otp_attempts_left`, `a11y_loading`, `a11y_verifying`); UI-21: моки по OpenAPI 0.5.0, удаление старых экранов по D-74/D-89; ключи A-onboarding §7 и `weekday_full_names`; UI-22 — 3 точки (D-91), `err_phone_not_allowed` только для клиентов | Sergei | done (#183) |
| UI-21 | Mobile: вход по коду с почты, экраны A2 вариант A (D-88); соцвход — после AUTH-02, устройство — UI-29, серверный выход — UI-30 (D-89) | Ivan → Leyla → Idrak | done (#101) |
| UI-21b | Mobile: кнопки Google/Apple и их AC из UI-21 (после AUTH-02); AZ-текст кнопки Apple (D-90) | Ivan → Leyla → Idrak | blocked (AUTH-02) |
| TECH-30 | Хвосты UI-21 (Idrak): плейсхолдер `ad@nümunə.az` противоречит валидации (Aleksandra/Sergei); тест «в SharedPreferences и Hive пусто»; тест блокировка 10:00 → Expired; обновить `apps/mobile/README.md` (моки 123456/111111, goldens); golden-эталоны снять на Mac | Ivan / Aleksandra / Sergei | todo |
| UI-22 | Mobile: онбординг сфера → имя и телефон → часы → Welcome (A-onboarding, D-91) | Ivan → Idrak | done (#105) |
| UI-23 | Mobile: услуги (M11, D-92) | Yuri → Ivan → Idrak | done (#107) |
| TECH-31 | Хвосты UI-23: тест ошибки не-409 над «Saxla»; `err_network` вместо `error_generic` на ошибке списка; дубли ключей `back`/`save` (Sergei); Aleksandra — проверить колесо «Başqa…» | Yuri / Sergei / Aleksandra | todo |
| UI-26 | Mobile: форма записи — создание по SHEASY и правка из карточки (M4) | Ivan → Idrak | done (#111) |
| TECH-32 | Хвосты UI-26: `CalendarScreen._today` → `toBaku` + тест около 21:00Z; «Saxla» неактивна в пустой форме (D-94); тесты телефона нового клиента и тапа FAB SHEASY; golden-эталоны формы и WorkHoursPicker переснять на Mac; ключи UI-26 в release-1 (Sergei) | Ivan / Sergei | done (#164; golden → MAC-01) |
| BOOK-03 | `profile.onlineBookingCount` в `GET /v1/me` и скрытие баннера на Home (D-95) | Sergei → Rufat → Ivan | review: Idrak ✅, PR #146 ждёт приёмки Tural |
| UI-27 | Mobile: клиенты — список, поиск, карточка, правка; вкладка «Müştərilər» (M9, D-96) | Yuri → Ivan → Idrak | done (#113) |
| TECH-33 | Хвосты UI-27: тест поиска по цифрам телефона; `err_network` на ошибках списков (клиенты, услуги); сообщение под неверным именем клиента; golden календаря/карточки переснять (даты строчными) | Yuri / Ivan | todo |
| UI-31 | Mobile: выходные и конфликты, штриховка в календаре (D-98) | Yuri → Ivan → Idrak | done (#115) |
| REL-01 | До релиза: репозиторий снова private (D-101); коммиты — с noreply-email; включить approval для fork PR | Nigar / Tural | todo |
| TECH-34 | Хвосты UI-31: тест «записал выходной → календарь отметил дату»; заменить похожие на реальные номера в моках/прототипе на явно фиктивные (Leyla) | Yuri | todo |
| UI-30 | Mobile: настройки и аккаунт — выход, выход со всех устройств, смена email, удаление по коду (D-84, D-85, D-100) | Yuri → Ivan → Leyla → Idrak | done (#118) |
| TECH-35 | Backend (Leyla по UI-30): `/v1/auth/logout` и `/v1/me/email/confirm` — refresh-токен из тела принадлежит тому же пользователю (и семье), что и access в заголовке; тест на чужой токен | Rufat → Leyla | done: уже реализовано в main (проверка Nigar 18.12) |
| TECH-36 | Хвосты UI-30 (Idrak): тесты `EMAIL_TAKEN` в шаге 2 и `OTP_INVALID` в шаге 3; integration-тест выход → реальный SecureCache пуст; при ревью следить, чтобы новые keepAlive-провайдеры аккаунта сбрасывались в `completeSignInProvider` | Yuri / Ivan | todo |
| UI-32 | Mobile: звонок и WhatsApp из карточки и детали записи (D-102) | Yuri → Ivan → Idrak | done (#123) |
| MOB-09 | Запуск debug-сборки на реальном iPhone через Xcode (скрипт, инструкция, ATS только в Debug, D-103) | Ivan → Leyla → Idrak | done (#131) |
| FB-01 | Иконка приложения — логотип Sheasy вместо иконки Flutter (iOS + Android, Debug «Sheasy Dev» тоже) | Aleksandra → Ivan → Idrak | review: CI ✅, PR #140 ждёт приёмки Tural (Android-иконка заработает с MOB-07) |
| FB-02 | «İstifadə şərtləri» и «Məxfilik siyasəti» — экран в приложении вместо веб-страницы (её нет), офлайн, AZ/RU/EN, текст-черновик с пометкой «Layihə» (D-104) | Sergei → Ivan → Idrak | review: Idrak ✅, PR #135 ждёт приёмки Tural |
| FB-03 | Онбординг «İxtisasınız nədir?» — живой визуал: 2–3 варианта прототипа, Tural выбирает | Aleksandra → Tural → Yuri/Ivan → Idrak | review: вариант C (Tural), Ivan ✅, Idrak ✅, PR #147 ждёт приёмки Tural |
| FB-04 | Рабочие часы: общий перерыв (fasilə) для всех дней одной настройкой, затем правка по дню; проверить то же для часов | Sergei → Aleksandra → Yuri → Ivan → Idrak | review: Rufat/Ivan ✅, Idrak ✅, PR #144 ждёт приёмки Tural; golden — на Mac |
| FB-05 | «Başqa xidmət» в записи автоматически добавляется в список услуг (цена, длительность), без дублей по названию; скрыта онлайн до включения мастером (D-111, D-114) | Ilgar → Rufat → Yuri → Ivan → Leyla 🟢 → Idrak ✅ | review: PR #137 ждёт приёмки Tural |
| FB-06 | Выбор клиента из контактов телефона через системный пикер, без доступа ко всей адресной книге (D-105); существующий клиент по телефону — без дубля | Sergei → Ivan → Leyla → Idrak | review: Leyla ✅, Idrak ✅, PR #143 ждёт приёмки Tural |
| FB-07 | В debug-сборке ссылка на онлайн-запись ведёт на тестовый web (`API_BASE_URL`-хост:3000), а не на `sheasy.az` | Nigar | done (#134) |
| FB-08 | Веб-страница онлайн-записи: кнопки (размер, состояния, главная всегда под рукой), скролл (лента дней/времени), отступы, отклик — цвета не трогаем | Aleksandra → Tural → Fidan → Idrak | review: вариант «подсветка + Davam et» (Tural), Idrak ✅, PR #145 ждёт приёмки Tural |
| MOB-10 | Тестовая сборка, которая открывается с иконки без Mac (profile/ad-hoc с dev bundle ID); облачный тестовый сервер — варианты и цена для Tural | Ivan + Qabil | отложено: Tural решил пока без затрат (D-109); варианты — docs/infra/test-environment-options.md (#142) |
| TECH-37 | Dev-профиль backend: `REDIS_URL` по умолчанию `redis://127.0.0.1:6379` — `localhost` резолвится в `::1`, а Redis в docker слушает только IPv4 (500 после смены сети 18.12) | Ilgar → Rufat | done (#139) |
| FIX-01 | Лист дня в графике: крестик и свайп закрывали лист без вопроса о несохранённых изменениях (баг с UI-24, нашёл Idrak в FB-04) | Ivan → Idrak | review: Idrak ✅, PR #148 ждёт приёмки Tural |
| FB-09 | Сферы Fitness, Yoga, Pilates вместо общего «Məşqçi» (D-116): backend (enum, миграция V3, OpenAPI 0.6.0, до 13 сфер), онбординг, web | Rufat / Ivan / Fidan → Idrak | review: Idrak ✅, backend+web PR #152, mobile в PR #147; слить #152 до #147 |
| TECH-39 | Хвосты FB-08 / web: смена языка на шаге 2–3 возвращает клиента на шаг 1 (`LocaleSwitch` теряет `?step=`); обновить `specs/screens/W1-booking-page.md` под FB-08; D-2: даты AZ в Chromium (проверить на Safari) | Fidan / Sergei | review: Idrak ✅, PR #153 (поверх FB-08 #145, слить после него) |
| TECH-40 | Хвосты FB-04 / FIX-01: «Fasiləni sil» выключать при 0 дней; окно несохранённых изменений в `CommonBreakSheet`; после merge FB-04 и FIX-01 снять `skip` с D1-тестов в `fb04_qa_test.dart`; переименовать тест «AC-C4» в `common_break_test.dart`; свайп с изменениями — шторка не едет за пальцем | Yuri / Ivan | todo |
| TECH-41 | Хвосты FB-03 / FB-05 / FB-06 / BOOK-03: свои иконки сфер вместо Lucide (Aleksandra); недостающие токены размеров в `tokens.dart`; `enabled:false` в semantics чипов при сохранении; спиннер `PrimaryButton` без подписи для скринридера; `SectorTile` → в общий виджет; Javadoc `@throws` у `lockBusiness`; FB-06 — `Podfile.lock` после первой сборки, правило «закреплять непроверенные native-зависимости» в SECURITY.md и фраза в Privacy Policy (Leyla); BOOK-03 — тест статусов completed/no_show | Ivan / Yuri / Rufat / Aleksandra / Leyla | todo |
| TECH-38 | Хвосты FB-02 (Idrak): цикл после `LEGAL_VERSION_MISMATCH` — решать вместе с принудительным обновлением/повторным согласием; парсер — снять BOM; AC-T4 `\bBir\p{L}` ложно ловит «Birinci», «Birgə»; в `sign_in_flow_test.dart` версия из `kTermsVersion`; golden PNG для legal сгенерировать на macOS | Ivan / Idrak | todo |
| TECH-42 | Хвосты FB-05: мок-режим mobile — `POST /v1/appointments` с `serviceName` не добавляет услугу (find-or-create); `POST /v1/services` не нормализует «’» как форма записи; правило на будущее (Leyla): любая вставка с FK на `businesses` + уникальный индекс, параллельная записи, сначала берёт бизнес-блокировку (в т.ч. будущий POST /v1/clients) | Yuri / Rufat | todo |
| TECH-43 | Мелкие хвосты 22.12: mobile — регистрация push молча игнорирует 429/5xx (после TECH-23); web — bidi-изоляция пользовательского текста; backend — частичный индекс для `OnlineBookingRetention`, когда записей станет много; закрепить Flutter 3.38 для разработчиков; `linux/flutter/ephemeral/.plugin_symlinks` убрать из git | Yuri / Fidan / Rufat / Qabil | in-progress (web bidi — #170; mobile push → UI-29; остальное todo) |
| SUP-T5 | Поддержка: блокировка страницы бизнеса `businesses.blocked_at` (V4); заблокированная страница = 404 как несуществующий slug; SQL блокировки/разблокировки — runbook §6.5a | Rufat / Leyla / Idrak | review (#166, Leyla ✅, Idrak ✅; мерж после V2–V3) |
| SUP-T7 | Журнал смен e-mail `email_change_log` (V5: HMAC адресов, 90 дней, CASCADE); ручная смена поддержкой тоже пишет запись (runbook §6.3) | Rufat / Leyla | review (#169, Leyla ✅, CI ✅; мерж после V4) |
| SUP-T8 | Запрет удаления аккаунта 7 дней после смены e-mail: 409 `DELETE_LOCKED_RECENT_EMAIL_CHANGE` + `lockedUntil`; mobile показывает дату и время по Баку | Rufat / Yuri / Ivan | review (#169 backend, #172 mobile — Ivan ✅) |
| SUP-T0 | Поддержка: отдельный порт 127.0.0.1:8081 + скрипт `/app/sheasy-support`, лимиты, журнал `support_actions` (SUP-T9, V7, 730 дней), команда завершения сессий (SUP-T2) | Rufat / Ilgar / Leyla / Idrak | review (#177, Leyla ✅, Idrak ✅, CI ✅; мерж после V5–V6) |
| SUP-T1 | Поддержка: поиск аккаунта по email, ссылке, телефону, маске; только маскированный вывод | Ilgar / Rufat / Leyla | review (#179, Rufat ✅, Leyla ✅, Idrak ✅, CI ✅; мерж после #178) |
| SUP-T6 | Поддержка: убрать чужой телефон со страницы мастера (`clear-phone`) | Ilgar / Rufat / Leyla | review (#178, Rufat ✅, Leyla ✅, Idrak ✅, CI ✅; мерж после #177) |
| SUP-T3 | Поддержка: смена e-mail (`change-email`), письма на старый и новый адрес, выход со всех устройств | Rufat / Leyla | review (#180, Leyla ✅ после фиксов гонок, Idrak ✅; мерж после #179) |
| SUP-T4 | Поддержка: удаление аккаунта (`delete-account`), запрет 7 дней после смены e-mail, лимит 5 удалений за 24 ч | Rufat / Leyla | review (#180, Leyla ✅ после фиксов гонок, Idrak ✅; мерж после #179) |
| SUP-DOC | Поддержка, хвосты спеки после QA: AC T3-C1 (в предпросмотре новый email полный, не маска), TC-08 §12 (неверный телефон отклоняет сам скрипт), runbook B/D — письмо на старый адрес вора стандартное «Если это были не вы»; `data-models.md` §11b `support_actions` после #169 | Sergei | done (#183, §11b data-models — этот PR) |
| TECH-44 | Остаток TECH-09: алерт на необычно большую выгрузку списков; лимит будущих записей на мастера | Rufat / Qabil | done (#184 лимит 2000 будущих записей, лимит 5000 строк списка, сигнал выгрузки; mobile-тексты #189; ручная проверка логов — runbook G; настоящий алерт — TECH-44a) |
| TECH-45 | Web-хвосты #170 (Idrak, Leyla): номер мастера/кнопка «Zəng et» в плашках «позвоните мастеру» (решение Sergei + Aleksandra); тот же слот после плашки сбрасывает флаг; флаг и ключ теряются при перезагрузке (хранить в `sessionStorage` только ключ+флаг); `<title>`/og:title — FSI/PDI для RTL-имён; сырой `%` → серая страница Next 400 | Sergei / Aleksandra / Fidan | review (#188, база — ветка #170; Leyla ✅, Idrak ✅; ждёт приёмки Tural) |
| TECH-44a | Алерт `list_export_large` (и лимитов `sms_daily_cap`, `booking_master_daily_limit`) на email Tural через Sentry (бесплатный план). Нужен аккаунт Sentry — решение Tural | Rufat / Qabil / Leyla | blocked (Tural: аккаунт) |
| TECH-49 | `AppointmentRepository.conflicts()` без LIMIT: checkOverlap — LIMIT 20 + `maxItems` в `details.conflicts`; публичный `SlotEngine.busy()` — склеивать интервалы в SQL (`range_agg`). Leyla: Low, после беты | Rufat / Leyla | todo |
| TECH-50 | Поиск клиентов: кривые апострофы (U+2018/2019/02BC) в запросе приводить к обычному, как в именах; запятая и дефис между словами в смешанном запросе («Aysel, 551») | Ilgar / Rufat | in progress (апострофы — #192 в main; запятая и дефис в смешанном запросе — после #186) |
| TECH-51 | Мелочи из QA/ревью: лимит 2000 проверяется раньше 404 на чужой `serviceId`; `RateLimiter.hit` TTL при значении 0; web — запись попытки в sessionStorage остаётся после определённого 4xx (поправить комментарий или очищать), после reload + 409 IDEMPOTENCY_CONFLICT — неточная плашка; проверить, что `displayName` отклоняет bidi/control-символы | Rufat / Fidan / Leyla | in progress (backend — #192 в main; web sessionStorage/плашка 409 — Fidan; bidi в displayName — Leyla) |
| SUP-G | Поддержка: шаблоны писем AZ/RU для runbook G («вы выгружали данные?», «сессии завершены») | Sergei | done (runbook T-18, T-19) |
| TECH-52 | Mobile: заметки к записи (500) и клиенту (1000) считать в code points, как backend (`maxLengthInCodePoints`); после #143 | Ivan / Idrak | todo |
| TECH-53 | Qabil: `apps/mobile/linux/flutter/ephemeral/.plugin_symlinks` в `.gitignore` и убрать из индекса | Qabil | todo |
| AUD-01 | Приёмка 22.12, web, страница записи: номер с `+994` или `0` разбирается верно (раньше `+994500000001` сохранялся как `+994994500000`), имя обязательное (D-141), ошибки сервера показываются у своих полей | Fidan → Leyla → Idrak | review: Leyla ✅, Idrak ✅, CI ✅, PR #199; в `main` вместе со сборкой (D-151, D-153) |
| AUD-02 | Приёмка 22.12, backend: имя клиента из любых видимых символов (D-139, D-140), цена завершённой записи (D-146), `bookedName` сравнивается через свёртку | Rufat → Leyla → Idrak | review: Leyla ✅, Idrak ✅, CI ✅, PR #200; не сливать без #202 (D-151) |
| AUD-03 | Приёмка 22.12, backend: 500 при новой записи с «Başqa xidmət» в сборке — `ServiceRepository` искал конфликт по `lower(name)`, а индекс после TECH-07 построен на `az_fold(name)` | Rufat | done в сборке приёмки (коммит c844e2a, ветка `fix/AUD-03-service-fold`); отдельного PR нет |
| AUD-04 | Приёмка 22.12, mobile: «Məbləğ» и сумма дня только по завершённым (D-142, D-143), экраны обновляются после действий, «сегодня» по Баку, базовый блок незакрытых записей (D-144), Главная без сети, «+ Qeyd» с выбранным днём | Ivan → Leyla → Idrak | review: PR #201; Leyla ⚠️ — после смены аккаунта могли остаться записи прежнего мастера, исправляется |
| AUD-05 | Приёмка 22.12, mobile: имя клиента по D-139, ошибки сервера у полей, язык сохраняется, правка профиля не стирает специальности, диалог несохранённых изменений, заглавная «İ», инициалы с эмодзи | Ivan → Leyla → Idrak | review: PR #202; Leyla ⚠️ — форма профиля брала данные прежнего аккаунта, исправляется |
| AUD-06 | Спецификации FB-10…FB-15, OpenAPI 0.9.0 (только FB-10 и FB-11), `specs/screens/W1-booking-page.md` | Sergei | done (ветка `docs/AUD-06-specs`; вливается вместе с кодом FB-10/FB-11, иначе упадёт тест контракта). FB-10 переписывается под D-152 |
| AUD-07 | Варианты дизайна по замечаниям приёмки: кнопка «+», блок незакрытых записей, особые часы на дату, подсказка e-mail (прототипы — ветка `design/AUD-07-variants`, `docs/design/prototypes/aud-22-12/`) | Aleksandra | ждёт выбора Tural: три вопроса заданы 22.12 |
| FB-10 | Особые часы на дату (D-136, D-152): backend (модель, слоты, конфликты с записями), mobile (вход из Календаря или из «İş qrafiki» — по выбору Tural), слоты на странице записи | Sergei → Rufat → Ivan → Fidan → Idrak | todo: спека под D-152 |
| FB-11 | Адрес мастера (D-137, D-138): необязательное поле профиля, видимость «после записи» или «всем», строка на странице записи и в подтверждении, ссылка на карту | Sergei ✅ → Aleksandra (один вариант) → Rufat → Ivan → Fidan → Leyla → Idrak | todo |
| FB-12 | Онбординг, шаг рабочих часов: «Ümumi fasilə», по умолчанию 13:00–14:00 (D-147); поверх FB-04 #144 | Sergei ✅ → Aleksandra (один вариант) → Ivan → Idrak | todo |
| FB-13 | Блок «Bağlanmamış qeydlər» по выбранному варианту, лист цены при «Tamamlandı», «Məbləği dəyiş» у завершённой записи (D-144…D-146) | Sergei ✅ → Ivan → Idrak | blocked: выбор варианта Tural (backend готов в #200) |
| FB-14 | Вход: подсказка формата e-mail под полем видна всегда, пример `aynur@gmail.com` (старый `ad@nümunə.az` не проходит наше же правило) | Sergei ✅ → Ivan → Idrak | todo (один вариант, показан Tural 22.12) |
| FB-15 | Имя клиента: правило D-139/D-140 в спеке; push обрезает имя по целым символам, чтобы не рвать эмодзи (вместе с NOTIFY-02) | Sergei → Rufat | спека done; push — todo |
| FB-16 | Кнопка «+» в нижнем меню по выбранному варианту (D-149) | Aleksandra ✅ → Ivan → Idrak | blocked: выбор варианта Tural |
| TECH-54 | Напоминание WhatsApp: если в имени клиента есть признаки ссылки (`/`, `@`, точка между символами без пробела), приветствие уходит без имени. До релиза 1 (Leyla: голый домен вроде «win.az» проходит правило имени) | Ivan → Leyla → Idrak | todo |
| TECH-55 | Смена аккаунта на одном телефоне (Leyla по #201/#202): общий сброс данных прежнего аккаунта в памяти; id пользователя в ключе дискового кэша записей; удаление старых диапазонов кэша | Ivan → Leyla | in progress: сброс записей и профиля — в #201 и #202; ключ кэша и старые диапазоны — todo |
| TECH-56 | Правка записи: замена клиента на нового (`client` в `UpdateAppointmentRequest`). Сейчас в приложении это скрыто с пояснением (AUD-05) | Sergei → Rufat → Ivan → Idrak | todo |
| TECH-57 | Сборка приёмки: свести `specs/api.openapi.yaml` (при слиянии веток потеряны описания и поля, версия откатилась до 0.5.1) и довести backend-тесты сборки до зелёных | Rufat / Sergei → Idrak | todo |
| TECH-58 | Хвосты приёмки 22.12: эмодзи 🙂‍↔️ и 🙂‍↕️ в имени дают `format`; «пустые» символы U+FFFC, U+303F и др. считаются видимыми; имя в NFD при онлайн-записи даёт лишнюю строку «Online: …»; web — текст для `BOOKING_REJECTED`, тест `VALIDATION_ERROR` для `clientPhone`, подсказка под неактивной кнопкой; «Qeyd» означает и запись, и заметку; Календарь без сети; инициал имени с маленькой «i»; `fields` не списком в `api_error.dart`; CSV-экспорт клиентов — экранировать имена, начинающиеся с `= + - @` | Rufat / Fidan / Ivan | todo |
| TECH-59 | Остальные находки аудита 22.12 (№11–№27 по коду — `docs/qa`, и список прохода на симуляторе с Mac Tural): разобрать и разложить по задачам | Nigar + Idrak | todo |
| TECH-60 | Mobile, запуск без ответа сервера: 20–25 секунд чёрный экран; после такого запуска имя и профиль не появляются, пока приложение не свернуть и не открыть снова (найдено на симуляторе 22.12) | Ivan → Idrak | todo |
| DOC-04 | Синхронизировать документы с решениями D-136…D-147 (список Sergei): release-1 §3.2, §6.9, §6.12 и D-49 (особые часы на дату); US-M-02, §6.9.1 r6, UI-22 r3, A-onboarding §5, текст `onb_hours_later` (перерыв в онбординге); M1-home-r1 п.2 и UI-25 («Məbləğ»); A2-sign-in §8 (пример e-mail); release-1 §6.10 r7 (цена завершённой записи); release-1 §6.11 r9, §6.13 r1, UI-10 (два правила имён, NFC); W1 стр. 25 «без карты» (адрес и ссылка на карту) | Sergei | todo |
| TECH-46 | Хвосты TECH-07: две свёртки (Java `TextFold` с транслитом RU и SQL `az_fold` без него) — следить, чтобы не разошлись; переименовать `ClientsApiTest.searchFoldsCaseOfAzerbaijaniLettersLikeTheCiDatabase`; при выборе хостинга проверить ICU-локаль `az` в Postgres; на постоянной dev-БД перед V6 — запрос на дубли услуг из #171 | Rufat / Qabil | todo |
| TECH-47 | Хвосты TECH-06: правило NFC/невидимые символы для имён клиентов записать в спеку (Sergei); NFC для названий услуг (TECH-08); mobile — телефон без пробелов (Ivan); runbook §6.3 — секрет в аргументе `openssl` виден в `ps` (Leyla, при аудите) | Sergei / Ivan / Leyla | todo |
| TECH-48 | Клиенты: NFC для имён клиентов (запись, онлайн-запись, правка клиента — D-123, release-1 §6.11 п. 9); поиск «буквы + цифры» = И (D-128, CLIENT-01 п. 5) | Ilgar → Rufat → Idrak | review (#186, Rufat ✅, Leyla ✅, Idrak ✅, CI ✅; ждёт приёмки Tural) |
| SUP-04 | Leyla по AUTH-03: в runbook поддержки (release-1 §8.2) — сценарий «украли телефон с открытой почтой, email сменили»: как подтвердить личность мастера и вернуть аккаунт | Nigar | todo |
| TECH-22 | Бэклог Idrak по BOOKING-02 (`docs/qa/BOOKING-02-qa.md`): Sergei — имена вида `www.casino.az` (§6.13 запрещает только `http`), OpenAPI 0.5.0 в AC, replay 24 ч отдаёт `confirmed` даже после отмены мастером и с другого устройства — записать в спеку; Fidan — 409 на свою же запись при повторе → «позвоните мастеру» | Sergei / Fidan | review (#170: web «позвоните мастеру»; Leyla ✅, Idrak ✅; в приёмке) |
| TECH-19 | Ежедневное обнуление `ip_hash`/`device_hash` в `online_bookings` старше 90 дней (§6.13 rule 8, data-models §10, SECURITY.md) — Leyla F-2 BOOKING-02. До беты | Ilgar → Rufat → Leyla | done (#155) |
| TECH-20 | По ревью Leyla BOOKING-02: Qabil — `HMAC_SECRET` 32 случайных байта, хранится отдельно от бэкапов БД, ротация в runbook R1-06 (F-5); Sergei — согласие хранит версию политики, показанную клиенту (F-6, после R1); Nigar/юрист — в сроках хранения Q-56 указать Redis-ответ идемпотентности до 24 ч (F-9) | Qabil / Sergei / Nigar | todo |
| TECH-23 | Лимит на `POST /v1/devices` (~30/час на пользователя, `429` без details) — Leyla F-3 NOTIFY-01. До беты | Ilgar → Rufat | done (#155) |
| TECH-18 | Бэклог Idrak по BOOKING-01 (`docs/qa/BOOKING-01-qa.md`): Sergei — 404 для slug вне 3–30 в описании параметра; Aleksandra/Fidan — группировка 26 слотов в день (утро/день/вечер) в UI-10, AZ-подписи на узком экране; Fidan — ответ firewall без JSON на slug с `%` → «не найдено» | Sergei / Aleksandra / Fidan | review (#170: firewall 400 → «не найдено»; группировка слотов уже в FB-08) |
| TECH-14 | Бэклог Idrak по PROFILE-02 (`docs/qa/PROFILE-02-qa.md`): Leyla — цифры 7/8/6 и двойники (`sheeasy`) вне правила бренд-токенов; Rufat — `reserveRandom` без проверки reserved (`usta-sheasy` ~1/2 млрд), устаревший комментарий в `IntegrationTest.createBusiness`; Ivan — trim slug в UI-28; Sergei — availability с вводом > 30 символов (400 или OpenAPI); data-models §3/§5 — составной FK, отложенный FK, триггеры guard/no-delete, env `SLUG_RESERVED*`, лимит по событиям | Leyla / Rufat / Ivan / Sergei | in progress (`reserveRandom` пропускает бренд-токены — #192; остальное по PROFILE-02-qa) |
| TECH-11 | Бэклог Idrak по CLIENT-01 (`docs/qa/CLIENT-01-qa.md`): Sergei — смешанный запрос «Aysel 551» сейчас ИЛИ; `@Size` у `query` считает UTF-16 (31 эмодзи → 400); после очистки телефона следующая запись с ним создаёт нового клиента (история делится); Ivan — приложение шлёт телефон `+994XXXXXXXXX` | Sergei / Ivan | in progress (Sergei — #183; поиск И — #186; телефон `+994…` в mobile подтверждён тестами, #193) |
| TECH-05 | Jackson глобально без приведения типов: `FAIL_ON_NUMBERS_FOR_ENUMS`, без `ACCEPT_FLOAT_AS_INT` и `ALLOW_COERCION_OF_SCALARS`, запрет Integer/Float/Boolean → String. Сейчас `{"locale":1}` → 200 `ru` (Idrak D1 PROFILE-01); снять `@Disabled` с `ProfileBoundaryTest.numericLocaleIsRejectedNotMappedToAnEnumIndex`; переписать `ServiceRequest` на типизированные поля. Меняет поведение смёрженных эндпоинтов (`"15"` → 400) — отдельный QA | Rufat → Idrak | done (#155) |
| TECH-07 | Свёртка az-букв (D-70) для уникальности имени услуги и поиска клиентов; алфавитная сортировка имён клиентов (сейчас байтовая — Idrak D1 CLIENT-01, снять `@Disabled` с `ClientBoundaryTest.clientsWithTheSameLastActivityAreSortedAlphabeticallyByName`, ICU-коллация); сейчас уникальность имени услуги для `I/ı`: «Iş» и «ış» сейчас разные (Idrak D1 SERVICE-01, Medium) — свёртка `I/İ/ı/i` в ключе индекса; снять `@Disabled` с `ServiceBoundaryTest.dotlessCapitalIIsTheSameNameAsDotlessLowercaseI`. То же проверить для имён клиентов. До релиза | Rufat → Idrak | review (#171, Idrak ✅; V6, мерж после V2–V5) |
| TECH-09 | Лимит запросов на пользователя (~300/мин) и алерт на необычно большую выгрузку списков (Leyla F-2 CLIENT-01); технический потолок будущих записей у мастера против накрутки (Leyla F-1 PROFILE-05). До беты | Rufat | done (#161: лимит 300/мин на пользователя; алерт на выгрузку и лимит будущих записей — TECH-44) |
| TECH-10 | Отклонять `U+0000` и управляющие символы во всех свободных текстах (сейчас `\u0000` в `notes` даёт 500, Leyla F-4); также `fcmToken` (только печатный ASCII) и `appVersion` (Leyla F-4 NOTIFY-01) — вместе с NFC/zero-width (TECH-06) | Sergei → Rufat | done (#155) |
| TECH-08 | Бэклог Idrak по SERVICE-01 (`docs/qa/SERVICE-01-qa.md`): Qabil — сверить `lower()` на прод-БД с CI (`postgres:16-alpine`, `en_US.utf8`), в prod/stg настройки лога PostgreSQL по правилу «PostgreSQL server log» в `docs/SECURITY.md` (Leyla F-1 CLIENT-01: `terse`, `log_parameter_max_length*=0`, `log_statement` none/ddl, проверка на stg, хранение ≤ 30 дней); Sergei — ведущие нули в цене, порядок при равном `createdAt`, `?active=false` = все, NFC/zero-width в имени; Ivan — формат поля цены | Qabil / Sergei / Ivan | todo |
| TECH-06 | Бэклог Idrak по PROFILE-01 (`docs/qa/PROFILE-01-qa.md`): тесты `Cache-Control: no-store` и параллельного первого `onboardingCompleted`; Ivan — mobile шлёт телефон без пробелов; Sergei — NFC и zero-width в имени | Rufat / Ivan / Sergei | review (#173: backend; mobile-часть — телефон без пробелов — todo) |
| TECH-04 | Лимит размера тела запроса для всего API: `StreamReadConstraints.maxDocumentLength` ~256 KB → `400 VALIDATION_ERROR`; тест > 1 MB на `PATCH /v1/me/profile` и публичный POST записи (Leyla F-1, `docs/security/PROFILE-01-review.md`). До BOOKING-02 | Rufat → Ilgar | done |
| SUP-03 | По ревью Leyla PROFILE-02 (F-5, F-6, D-76): в Privacy Policy — slug удалённого аккаунта хранится навсегда (вопрос юристу); в Terms — адрес для жалоб и запрет чужих названий; в инструкции поддержки — блокировка страницы самозванца без передачи ссылки | Nigar → Leyla, юрист | todo |
| SUP-02 | Чужой телефон мастера (Leyla F-2, 🟡): подсказка «номер увидят клиенты» под полем, пункт в Terms, адрес для жалоб, порядок отключения записи поддержкой | Nigar → Aleksandra / Sergei | todo |
| DOC-02 | После APPT-01: data-models §8/§9/§16 — составные FK `appointments → clients/services` и `UNIQUE (business_id, id)` на `clients`, `services`; OpenAPI `updateAppointment` 404 — ещё `CLIENT_NOT_FOUND`, `SERVICE_NOT_FOUND` (Leyla F-2); APPT-01 task — D-73 и `CLIENT_NOT_FOUND` в заметке ревью; решить код ошибки при `clientId`+`client` вместе (сейчас `format`) | Sergei | done (#183, D-128) |
| TECH-13 | Бэклог Idrak по APPT-01 (`docs/qa/APPT-01-qa.md`): Ivan — после `completed → scheduled` клиент остаётся наверху «Müştərilər» (GREATEST), учесть в UX; TECH-10 — `\u0000` в notes записи | Ivan / Rufat | done частично (#155); остаток в TECH-33 |
| TECH-12 | Перенести `AppointmentView` и `Paged` из `clients` в `appointments` (`refactor`) до BOOKING-02 | Rufat | obsolete (безвредно, P2-рефакторинг при случае) |
| DOC-01 | Синхронизировать задачу PROFILE-03 с кодом (`businessId`, OpenAPI 0.5.0, data-models §6.1–6.2, правило 9 про `breakIndex`), в OpenAPI PUT 200: «breaks sorted» | Sergei | done (#183) |
| TECH-03 | Бэклог Idrak по PROFILE-03 (`docs/qa/PROFILE-03-qa.md`): `weekday: 1.5` не должен усекаться до 1; тест правила 12 (Pro по тем же правилам); переиспользовать вектор правила 11 в PROFILE-05 | Rufat / Ilgar | done (#155), проверка Idrak в R1-07 |

## E1 — Mobile UI на моках (P1)

| ID | Задача | Владелец | Статус |
|---|---|---|---|
| AUTH-UI | Splash, регистрация (5 шагов), вход (3 шага) | flutter-dev | obsolete (UI-21 #101) |
| UI-01 | Home + Bottom Navigation | flutter-dev | obsolete (UI-25) |
| UI-02 | Calendar | flutter-dev | obsolete (UI-25) |
| UI-03 | Analytics (вместо Finance) по D-06/D-24, целиком в Free (D-25), **релиз 2** (D-30): прототипы готовы, вариант B выбран (D-36); открыты Q-53, Q-54 | Aleksandra → Sergei → Ivan | design |
| MOB-01 | Переименовать `BirClickFab` → `SheasyFab` (D-01, D-16) | Nigar | done |
| CI-01 | Mobile CI: `flutter analyze` + тесты (без golden) на каждый PR | Nigar | done |
| QA-01 | Golden-эталоны Home: сгенерировать на macOS и закоммитить (`flutter test --update-goldens`) | qa | todo → MAC-01 |
| MOB-02 | Settings: довести экран до спеки | Ivan / Yuri | done (UI-30 #118) |
| MOB-03 | Расхождения кода с Figma по аудиту: R-03 (точки прогресса входа), R-11 (список записей на Home), R-15 (длительность не локализована), R-17 (второй набор цветов в `AppTheme.dark`), R-21 (кнопки < 44 pt) | Ivan / Yuri | obsolete (новые экраны по HTML-прототипам) |
| MOB-04 | Тексты UI по D-23 (`.arb`) | Yuri | obsolete (тексты в .arb по каждой UI-задаче) |
| MOB-05 | Онбординг: шаги имени и рабочих часов (D-20) | Sergei → Aleksandra → Yuri | done (UI-22 #105) |
| SEC-01 | Ревью правил пароля (D-22) | Leyla | obsolete (паролей нет, D-56) |
| UI-04+ | Остальные экраны A1–A7, M1–M13 | — | obsolete (UI-20…UI-32) |

## E2 — Backend MVP (P1)

Согласно `docs/ROADMAP.md`, Phase 1: auth (register, OTP, login, refresh, reset), profile, services, clients, appointments, finance. Задачи заводит system-analyst после E0-06.

## E3 — Интеграция mobile ↔ backend (P1)

После E1 и E2.

## E5 — Pro (отложено, D-25)

STT/голосовой ввод, умные push и напоминания, онлайн-запись, paywall и подписки, эквайринг. Вернуться после решения Tural.

## E4 — v1.1 (P2)

- «Истории» в аналитике (D-15)
