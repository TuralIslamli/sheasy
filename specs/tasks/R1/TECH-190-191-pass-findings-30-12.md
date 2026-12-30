# TECH-190 и TECH-191: находки прохода 30.12.2026

Статус: спецификация готова · Автор: Sergei (аналитик) · 30.12.2026
База: сборка приёмки `56c3944`. Исполнитель обеих задач: Ivan (Flutter senior), TECH-190 вместе с FB-18. Free и Pro одинаково. Сервер, `specs/api.openapi.yaml` и `specs/data-models.md` не меняются.

«Наблюдение» — проход на симуляторе iPhone 15 Pro. «Код» — прочитано в коде; приложение автором не запускалось. `[авто]` — автотест, `[руками]` — телефон или симулятор.

---

## 🎫 TASK: [TECH-190] Онлайн-запись выключена — тексты о ней молчат

Размер: **S** (тексты и условие в 11 местах; первая оценка XS была для одного окна).

### Context
Мастер выключил онлайн-запись, а приложение обещает: «Online qeyd üçün vaxtlar da buna uyğun dəyişəcək».

### Сейчас
- Наблюдение: при выключенной записи так говорит окно «Adi qrafikə qaytarılsın?».
- Код: от состояния записи зависят только сообщения `special_saved` и `special_saved_later` и карточка Главной. Остальные тексты показаны всегда.

### Business Rules
1. **Признак.** Запись включена, когда `currentMeProvider` отдаёт профиль и `profile.bookingEnabled == true` (`GET /v1/me`; на сервере то же, что отсутствие `booking_disabled` в `bookingReadiness.missing`).
2. Профиль не загружен → как при выключенной. Повторная загрузка или её ошибка сохраняет последнее известное значение. Ради текста новый запрос не отправляется.
3. **Выключена** → часть текста про онлайн-запись не показывается, остальное остаётся, по таблице ниже. **Включена** → текст прежний, слово в слово.
4. Текст на экране меняется вместе с признаком. Окно подтверждения берёт признак при открытии и, пока открыто, не меняется.
5. Сообщения `special_saved` и `special_saved_later` по-прежнему зависят от `bookingReadiness.ready` (TECH-138): при выключенной записи это уже «Yadda saxlanıldı».
6. Условие написано один раз и используется всеми местами.

### Тексты, которые меняются

| Ключ | Когда показан | Файл | Запись выключена |
|---|---|---|---|
| `special_back_body` | вопрос «Adi qrafikə qaytarılsın?» | `special_day_editor.dart` | `special_back_body_off` |
| `days_off_delete_body` | вопрос об удалении выходного или отпуска: из листа выходного и из дня календаря | `special_day_editor.dart` | `days_off_delete_body_off` |
| `wh_common_break_remove_body` | вопрос об удалении общего перерыва | `common_break_sheet.dart` | `wh_common_break_remove_body_off` |
| `appt_cancel_body` | вопрос об отмене записи, время которой не прошло | `appointment_detail_sheet.dart`, `unclosed_block.dart` | `appt_cancel_body_past` (есть) |
| `calendar_day_off_info` | «Təqvim», выходной с оставшимися записями | `day_summary.dart` | `calendar_day_off_info_off` |
| `days_off_empty_hint` | «İş qrafiki», особых дней нет | `days_off_section.dart` | `days_off_empty_hint_off` |
| `wh_off_sub` | день недели выключен | `day_editor_sheet.dart` | `wh_day_off` (есть) |
| `special_closed_caption` | дата закрыта целиком | `day_editor_sheet.dart` | `special_list_closed` (есть) |
| `services_empty_hint` | «Xidmətlər», список пуст | `services_screen.dart` | подсказки нет; заголовок и кнопка остаются |
| `onb_phone_hint` | «Profil», поле номера | `profile_edit_screen.dart` | подсказки нет |

### Тексты, которые не меняются

| Ключи | Почему |
|---|---|
| `onb_*`, `welcome_body` в регистрации, в том числе `onb_phone_hint` и `onb_break_hint` | запись у нового мастера включена; тексты объясняют, для чего данные |
| `service_visible`, `service_visible_sub`, `address_vis_after`, `address_vis_public` | подпись самой настройки: что увидят клиенты, когда запись работает |
| экран «Online qeyd» (`ob_*`, `slug_*`) | это и есть настройка записи, выключенное состояние там показано |
| `home_share_*`, `home_blocked_*`, `ob_readiness_title` на Главной | уже зависят от состояния записи |
| `delete_warning` | ссылка перестанет работать при любом состоянии |
| `days_off_label_hint`, `appt_cancel_online_hint`, `appt_online_name`, `badge_online` | ничего не обещают об онлайн-записи или говорят о сделанной записи |

### Localization

| Ключ (новый) | AZ | RU | EN |
|---|---|---|---|
| `special_back_body_off` | {date} üçün xüsusi qrafik silinəcək, adi iş qrafiki qayıdacaq. Mövcud qeydlər dəyişməyəcək. | Особый график на {date} удалится, вернётся обычный. Существующие записи не изменятся. | The special schedule for {date} will be deleted and your usual schedule applies again. Existing appointments will not change. |
| `days_off_delete_body_off` | {date} üçün adi iş qrafiki qayıdacaq. | {date}: вернётся обычный график. | {date}: your usual schedule applies again. |
| `wh_common_break_remove_body_off` | {time} fasiləsi bu günlərdən silinəcək: {days}. Mövcud qeydlər və digər fasilələr dəyişməyəcək. | Перерыв {time} удалится в дни: {days}. Существующие записи и другие перерывы не изменятся. | The {time} break will be deleted on: {days}. Existing appointments and other breaks will not change. |
| `calendar_day_off_info_off` | İstirahət günü. Bu tarixdə {count} qeyd qalıb, ləğv edilməyib. | Выходной. На этот день {count, plural, one{осталась {count} запись, она не отменена} few{осталось {count} записи, они не отменены} many{осталось {count} записей, они не отменены} other{осталось {count} записи, они не отменены}}. | Day off. {count, plural, one{{count} appointment remains on this day; it is not cancelled} other{{count} appointments remain on this day; they are not cancelled}}. |
| `days_off_empty_hint_off` | Məzuniyyət və ya qeyri-iş günü əlavə edin. | Добавьте отпуск или нерабочий день. | Add a vacation or a non-working day. |

Каждый новый текст — прежний без части про онлайн-запись. Существующие ключи: `appt_cancel_body_past`, `wh_day_off`, `special_list_closed`.

### ✅ Acceptance Criteria
- [ ] 190-AC1 [авто, падает] Запись выключена → «Adi qrafikə qaytar» → вопрос с `special_back_body_off`, слов об онлайн-записи нет. AZ, RU, EN.
- [ ] 190-AC2 [авто, падает] Запись выключена → каждое из остальных мест таблицы показывает текст последнего столбца; `appt_cancel_body` проверен в обоих файлах, `days_off_delete_body` — в обоих входах.
- [ ] 190-AC3 [авто] Запись включена → во всех местах таблицы прежний текст целиком.
- [ ] 190-AC4 [авто] Запись включена, но не хватает услуги (`missing: [services]`) → прежний текст.
- [ ] 190-AC5 [авто] Профиль ещё загружается или не загрузился ни разу → тексты как при выключенной; профиль пришёл с включённой записью → открытый экран показал прежний текст.
- [ ] 190-AC6 [авто] Профиль был загружен с включённой записью, повторная загрузка не удалась → тексты как при включённой.
- [ ] 190-AC7 [авто] Мастер выключил запись в «Online qeyd» и вернулся в «İş qrafiki» → тексты новые без перезапуска.
- [ ] 190-AC8 [авто] Запись отменяется после прошедшего времени → `appt_cancel_body_past` при любом состоянии записи.
- [ ] 190-AC9 [авто] Запись выключена, особые часы сохранены → «Yadda saxlanıldı», как сейчас.
- [ ] 190-AC10 [авто] `calendar_day_off_info_off` на RU и EN для 1, 2 и 5 записей: число и форма слова верны.
- [ ] 190-AC11 [руками] Выключить запись и вернуть особый день к обычному графику: в вопросе нет слов об онлайн-записи.

### 🚫 Out of Scope
Включённая, но не готовая запись; действие самих кнопок; тексты страницы записи; тексты регистрации.

---

## 🎫 TASK: [TECH-191] Ошибка сохранения с повтором держится 10 секунд

Размер: **XS**.

### Context
В регистрации без сети сообщение с «Yenidən cəhd et» исчезает через 4 секунды. Кнопка шага остаётся, тупика нет, но причину легко пропустить.

### Сейчас
Код: `showRetrySnack` вызывает `showMessage` без срока, по умолчанию 4 с. При экранном дикторе сообщение с действием держится до закрытия. Повторная отправка кнопкой шага и переход на другой шаг сообщение не убирают.

**Все вызовы `showMessage` с действием:**

| Вызов | Действие | Под правилом |
|---|---|---|
| `retry_snack.dart`, `showRetrySnack`: `sector_step.dart`, `name_step.dart`, `hours_step.dart`, `welcome_screen.dart` | «Yenidən cəhd et» | да, 10 с |
| `home_screen.dart`, `_onOutcome`: запись закрыта из «Bağlanmamış qeydlər» | «Geri al» | нет, 5 с |

Остальные вызовы действия не имеют и сроки сохраняют: 4 с, «Kopyalandı» (`ob_copied`) — 2 с.

### Business Rules
1. Сообщение о неудавшемся сохранении с повтором держится 10 секунд. Срок задан в `showRetrySnack`, срок по умолчанию в `showMessage` не меняется.
2. При экранном дикторе — до закрытия, как сейчас.
3. «Geri al» на Главной — 5 секунд, как сейчас.
4. Новая отправка (кнопкой шага или «Yenidən cəhd et») и уход с шага (дальше, назад, «Keç») убирают сообщение сразу. Без этого за 10 секунд оно попало бы на следующий шаг и повторило бы сохранение прежнего.

### ✅ Acceptance Criteria
- [ ] 191-AC1 [авто, падает] Нет сети → сохранение на каждом из четырёх экранов → через 9 с сообщение видно, через 11 с его нет.
- [ ] 191-AC2 [авто] Экранный диктор включён → через 11 с сообщение на месте.
- [ ] 191-AC3 [авто, падает] Сообщение видно, нажата кнопка шага → сообщения нет, пока идёт отправка; снова ошибка → одно новое сообщение на 10 с.
- [ ] 191-AC4 [авто, падает] Сообщение видно → успешное сохранение, «назад» или «Keç» → на следующем экране сообщения нет.
- [ ] 191-AC5 [авто] «Yenidən cəhd et» нажато дважды подряд → один запрос.
- [ ] 191-AC6 [авто] «Geri al» на Главной исчезает через 5 с; сообщение без действия — через 4 с; «Kopyalandı» — через 2 с.

### Files
`onboarding/presentation/widgets/retry_snack.dart`, четыре экрана регистрации (правило 4). Тест «rule 8 … leaves after 4 s» в `test/features/messages_test.dart` меняется на 10 с.

### 🚫 Out of Scope
Ошибки внутри листов и карточек (они не исчезают); сообщения без действия; вид сообщения.

---

## Endpoints in Scope
Нет новых. TECH-190 читает уже загруженный `GET /v1/me`.

## Definition of Done
`flutter analyze` без ошибок, `[авто]` зелёные, AZ, RU, EN, вердикт Idrak, 190-AC11 пройден.
