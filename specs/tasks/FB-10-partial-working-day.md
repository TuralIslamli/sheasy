## 🎫 TASK: [FB-10] Особые часы на дату: свои часы работы на одну дату

Статус: принято PO 23.12.2026 (D-212, D-216); точка входа выбрана Tural 23.12.2026: из Календаря (D-227). Backend в сборке приёмки (PR #206); mobile — код готов, ветка `feat/FB-10-special-days-mobile` · Автор: Sergei · 22.12.2026, обновлено 23.12.2026
Источник: замечание Tural №4 на приёмке 22.12.2026; D-136 (делаем до релиза 1, снимает Q-57); D-152 (модель «особые часы на дату»).
Дизайн: Aleksandra, ветка `design/AUD-07-variants`, прототип `docs/design/prototypes/aud-22-12/partial-day.html` + `README.md`. Точка входа — вариант B прототипа, «Из Календаря» (D-227).
Исполнители (предложение): backend **Rufat** (схема, слоты, конфликты) · mobile **Ivan** (редактор, список, Календарь; рутину можно отдать Yuri) · web — кода нет, только регресс · QA **Idrak**.
Сложность: backend **M**, mobile **M**, web **—**.
OpenAPI 0.9.0: `GET /v1/me/special-days`, `PUT` и `DELETE /v1/me/special-days/{date}`, схемы `SpecialDay` и `SpecialDayRequest`; дополнены описания `POST` / `PATCH /v1/me/days-off`, слотов и конфликтов. Модель данных: `specs/data-models.md` §6.4–6.5.

### Решение PO (D-212, 23.12.2026)

1. **Mobile сделан до выбора точки входа.** От неё зависела только навигация (раздел «Навигация»); редактор даты, сохранение, список «Xüsusi günlər», отметка и строка часов в Календаре, проверка конфликтов (правила 23–36) — нет.
2. **Точка входа — из Календаря** (Tural, D-227): кнопка `special_change` в строке «İş saatları» Календаря и подсказка `special_hint_calendar` под списком. В ветке это уже сделано, менять ничего не нужно.
3. **Ветку можно вливать** в сборку приёмки после слияния с текущей сборкой, критерия AC23 задачи TECH-89 и повторной проверки Idrak (D-227).
4. **Тексты** из раздела Localization приняты, включая строки с пометкой «Sergei».
5. Вопросы 3 и 4 раздела «Discrepancies / Open Questions» остаются закрытыми: лист конфликтов — существующий (UI-31), пометки «İş saatlarından kənar» на карточках записей нет.

### Решение PO (D-216, 23.12.2026)

Источник: готовый код Ivan (`7d649fc`) и сверка вида Aleksandra на 270 снимках (`/mnt/project-files/acceptance/fb10-renders/`, общая папка проекта, не репозиторий).

1. **Правило 32 изменено.** Нажатие на особый день открывает редактор даты; нажатие на любой выходной, однодневный или диапазон, открывает прежний лист выходного (UI-31). Причина: в редакторе даты у однодневного выходного нельзя изменить подпись и нельзя растянуть его в диапазон, а до FB-10 это было возможно; к тому же две одинаковые на вид строки («31 dekabr» и «1 – 5 yanvar») открывали разные листы. Сделать закрытую дату частично рабочей мастер может через точку входа. Если через неё открыть выходной с подписью и задать часы, подпись удаляется без предупреждения (правило 9) — это принято.
2. **Правки вида, обязательные до приёмки:** строка часов в Календаре при ширине 320 и тексте ×2 не рвёт текст по буквам — при крупном тексте `special_change` уходит под текст, к левому краю текстовой колонки, отступ `AppSpace.s2`, нажимается по-прежнему вся строка; интервал времени не рвётся посередине («13:00 –» / «14:00») — неразрывные пробелы вокруг тире, перенос допустим только у « · » и перед словом «fasilə».
3. **Правки вида в этой же ветке:** в легенде месяца вторая отметка — точка 5 pt `statusWarning` и текст `special_legend`, отметки переносятся при крупном тексте; зачёркнутый прежний перерыв стоит у того перерыва, который его заменил (сначала сопоставляются перерывы, пересекающиеся по времени, остальные по порядку); дата не рвётся между числом и месяцем («28» / «dekabr») — неразрывный пробел.
4. **Лист конфликтов, одна запись.** Текст `conflicts_body` получает форму единственного числа: для одной даты одна запись — частый случай, а текст говорил «Onlar» и «müştərilərlə».
5. **Отступления Ivan от прототипа приняты** (Aleksandra согласна): диапазон в одном месяце «1 – 5 yanvar» во всех местах; зачёркнутое сравнивается с недельным графиком; «Adi qrafikə qaytar» видна только при исключении; часы и перерыв в первой строке Календаря; точка с белым кольцом на выбранном дне; «Davam edir» переносится под даты; шкала дня расширяется за 08–20; у листа нет полоски-ручки; `AppRadius.sm` = 8. `404` на `DELETE` после «Saxla» закрывает лист с тостом (с 24.12.2026 это тост `saved`, правило 30; для «Adi qrafikə qaytar» — правило 28); ошибка `WORKING_HOURS_INVALID` в режиме даты показана у поля или перерыва.
6. **Не в эту задачу:** крупный текст при ширине 320 вне новых экранов (TECH-81, TECH-78); «Dəyiş» на дате внутри отпуска мог бы сразу открывать лист этого отпуска — идея, в бэклог.

| Ключ | Есть сейчас | AZ | RU | EN |
|---|---|---|---|---|
| `special_legend` | новый | Xüsusi saatlar | Особые часы | Custom hours |
| `conflicts_body_one` | новый | 1 qeyd yeni qrafikə düşmür. O ləğv edilməyib — müştəri ilə əlaqə saxlayın | 1 запись не попадает в новый график. Она не отменена — свяжитесь с клиентом | 1 appointment falls outside your new schedule. It is not cancelled — contact the client |
| `conflicts_body`, две и больше | **есть**, слова не менять | {count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın | {count} запись не попадает / записи не попадают / записей не попадают в новый график. Они не отменены — свяжитесь с клиентами | {count} appointments fall outside your new schedule. They are not cancelled — contact the clients |

Текст для одной записи — отдельный ключ `conflicts_body_one`; приложение берёт его, когда вне графика ровно одна запись. Через `=1` внутри `conflicts_body` это не делается: генератор Flutter считает `=1` и `one` одной формой и первую отбрасывает, для 21 записи в русском получился бы текст единственного числа (проверено Ivan при правке, `331ad00`).

Сделано в `331ad00` с отличиями от пунктов 2 и 3, принятыми PO: внутри интервала после тире добавлен невидимый знак U+2060 — одного неразрывного пробела мало, перенос после тире оставался; в строке часов Календаря перенос после слова «fasilə» разрешён (на ширине 320 «перерыв 13:00 – 15:00» шире колонки); «Dəyiş» уходит под текст при тексте крупнее ×1.2; неразрывная дата сделана в подсказке листа выходного и в тексте отпуска, в заголовках и строках списков дата при крупном тексте ещё может разорваться (TECH-78). Баннер конфликтов обновляется после любого изменения выходного или особого дня (`reloadDateExceptions`).

### Context

Мастер задаёт часы работы по дням недели. В конкретную дату часто нужно иначе: уйти в 17:00 вместо 19:00, вернуться с обеда в 15:00, перед праздником работать до 21:00 или выйти в свой выходной день недели. Сейчас дату можно только закрыть целиком. Без особых часов клиент онлайн записывается на время, когда мастера нет, или не может записаться, когда мастер готов работать.

### User stories

1. Как мастер, я открываю дату и меняю её часы и перерывы. Недельный график не меняется.
2. Как мастер, я могу и сократить день, и удлинить его, и открыть свой выходной день недели на эту дату.
3. Как мастер, тем же редактором я закрываю дату целиком (выключатель «İş günü»).
4. Как мастер, одной кнопкой «Adi qrafikə qaytar» я возвращаю дату к обычному графику.
5. Как мастер, если на дату уже есть записи вне новых часов, я вижу их список. Они не отменяются.
6. Как мастер, я вижу все особые даты в «İş qrafiki», а в Календаре они отмечены.
7. Как клиент на странице записи, я вижу свободное время по часам этой даты. Почему время недоступно, мне не говорят.

### Решения по модели

**Особый день** (`special_days`) — часы работы и 0–3 перерыва на **одну дату**. Особый день всегда рабочий. На свою дату он полностью заменяет недельный шаблон: может сократить день, удлинить его или открыть нерабочий день недели.

**Закрытая дата — это выходной** (`days_off`), как сейчас. Флага «не работаю» у особого дня нет. Почему так проще:
- «закрыто» хранится в одном месте. Слоты, конфликты с причиной `day_off`, штриховка в Календаре (D-98), подписи и отпуска-диапазоны уже работают на `days_off` и не меняются;
- у особого дня одно значение — «в эту дату работаю в эти часы». Нет двух способов записать закрытую дату и правила, какой из них главнее.

**У одной даты не бывает и выходного, и особого дня** (правила 9–11). Сервер следит за этим сам, под блокировкой бизнеса.

Эффективное рабочее время локальной даты D (Asia/Baku):

```
если D внутри выходного                 → нет рабочего времени
иначе если у D есть особый день S       → [S.start, S.end) минус перерывы S
иначе если день недели D рабочий        → [start, end) дня недели минус его перерывы
иначе                                   → нет рабочего времени
```

### Scope

1. Backend: таблицы `special_days` и `special_day_breaks`, миграция, три эндпоинта, взаимодействие с выходными, движок слотов и повторная проверка онлайн-записи, конфликты, событие.
2. Mobile: редактор даты (лист дня недели `DayEditorSheet` в «режиме даты» по прототипу), список «Xüsusi günlər» в «İş qrafiki», отметка и строка часов в Календаре, проверка конфликтов после сохранения, вход из Календаря (правила 37, 38).
3. Web: кода нет. Страница записи получает слоты от сервера; нужен регресс.

### Flow (пример из прототипа)

Сегодня 22.12.2026. Четверг 24.12 по неделе: 10:00–19:00, перерыв 13:00–14:00. На 24.12 есть одна запись: Murad Əliyev 17:30–18:30.

1. Мастер открывает редактор даты 24.12 (как попасть — раздел «Навигация»). Видно: `special_only_this_date`, «İş günü» включён, 10:00–19:00, перерыв 13:00–14:00, строка «Adi qrafik (cümə axşamı): 10:00 – 19:00 · fasilə 13:00 – 14:00». «Saxla» неактивна: изменений нет.
2. Мастер ставит конец 17:00 и перерыв 13:00–15:00. Рядом с новыми значениями видны старые, зачёркнутые: 19:00 и 13:00 – 14:00.
3. «Saxla» → `PUT /v1/me/special-days/2026-12-24` с телом `{"start":"10:00","end":"17:00","breaks":[{"start":"13:00","end":"15:00"}]}` → `200 SpecialDay`.
4. Mobile → `GET /v1/me/schedule-conflicts?from=2026-12-24&to=2026-12-24` → `total = 1` (Murad 17:30–18:30, `reason = outside_working_hours`) → лист конфликтов (UI-31) с кнопкой «Zəng et». При `total = 0` — тост `special_saved`, если страница записи принимает клиентов (дата позже «сегодня + 30 дней» — `special_saved_later`), иначе `saved` (правило 29).
5. Слоты 24.12 для услуги 60 минут (других записей нет): `10:00…12:00` (9 вариантов) и `15:00…16:00` (5 вариантов).
6. «Adi qrafikə qaytar» → вопрос `special_back_confirm` с текстом `special_back_body` («24 dekabr üçün …») → красная «Qaytar» → `DELETE /v1/me/special-days/2026-12-24` → `204` → снова проверка конфликтов → дата идёт по неделе.

### Business Rules

**Даты**

1. Особый день задаётся на одну локальную дату `date` (Asia/Baku), `today ≤ date ≤ today + 365`. Сегодня можно: это частый случай «сегодня ухожу раньше». Дата раньше сегодня → `400 VALIDATION_ERROR {field: date, code: min}`; позже `today + 365` → `{field: date, code: max}`; не `YYYY-MM-DD` или несуществующая дата → `{field: date, code: format}`.
2. На дату не больше одного особого дня (ключ — бизнес + дата), поэтому текущих и будущих особых дней не больше 366. Отдельного лимита и кода ошибки нет.
3. Прошедшие особые дни (`date < today`) хранятся до удаления аккаунта, но `GET` их не возвращает, а `DELETE` прошедшей даты → `404 NOT_FOUND`.

**Часы и перерывы (те же правила, что у дня недели)**

4. Тело `PUT`: `start`, `end` (`HH:mm`) и `breaks` (массив `{start, end}`). Все три поля обязательны, `breaks` может быть пустым. Нет поля или `null` → `400 VALIDATION_ERROR {field, code: required}`; время не в формате `HH:mm` (например `"24:00"`, `"9:00"`) → `{field, code: pattern}`; поля перерывов называются `breaks[i].start` / `breaks[i].end`.
5. Время на сетке 15 минут, `start < end ≤ 23:45`, без перехода через полночь. Каждый перерыв: `start < break.start < break.end < end`. Перерывы не пересекаются (касание разрешено). Перерывов не больше 3.
6. Нарушение правила 5 → `400 WORKING_HOURS_INVALID`, первая найденная ошибка, порядок как у недельных часов: сетка часов → `start < end ≤ 23:45` → число перерывов → по каждому перерыву после сортировки по началу (сетка → начало раньше конца → внутри часов → пересечение с предыдущим). `details.reason ∈ {not_on_grid, start_not_before_end, too_many_breaks, break_start_not_before_end, break_outside_hours, break_overlap}`; у перерывов есть `details.breakIndex` (с 0, после сортировки); `details.weekday` = ISO-день недели даты (общий валидатор с `PUT /v1/me/working-hours`).
7. Порядок проверок `PUT`: `date` (формат → `min` → `max`) → форма тела (`VALIDATION_ERROR`, все неверные поля сразу) → правила 5–6 → под блокировкой бизнеса правило 10.
8. `PUT` заменяет особый день целиком (часы и все перерывы) в одной транзакции и всегда отвечает `200` нормализованным `SpecialDay`: перерывы отсортированы по началу. Часы, равные недельному шаблону, сервер принимает и хранит как есть.

**Выходные и особые дни**

9. `PUT` особого дня на дату, закрытую **однодневным** выходным (`startDate = endDate = date`): выходной удаляется в той же транзакции (вместе с подписью), дата открывается с новыми часами.
10. `PUT` особого дня на дату внутри **многодневного** выходного: `409 DAY_OFF_OVERLAP` с `details.conflictingDayOffId`. Ничего не меняется. Сначала нужно изменить этот выходной.
11. Создание или изменение выходного (`POST /v1/me/days-off`, `PATCH /v1/me/days-off/{dayOffId}`): особые дни всех дат итогового диапазона удаляются в той же транзакции. Закрыть дату можно всегда. Остальные правила выходных не меняются: лимит 100 текущих диапазонов, `DAY_OFF_OVERLAP` между выходными.
12. Каждая запись (`PUT` / `DELETE` особого дня, запись выходного, `PUT /v1/me/working-hours`) берёт блокировку бизнеса (`SELECT … FROM businesses WHERE id = ? FOR UPDATE`), как сейчас. Онлайн-запись, которая проверяет время под той же блокировкой, не может проскочить в момент сохранения.
13. `DELETE /v1/me/special-days/{date}` → `204`, дата снова идёт по недельному шаблону. Если текущего особого дня на эту дату нет → `404 NOT_FOUND`. Неверный формат даты → `400 VALIDATION_ERROR {field: date, code: format}`.
14. `PUT /v1/me/working-hours` особые дни не меняет: на свою дату особый день важнее недели.

**Слоты и онлайн-запись**

15. Движок слотов (release-1 §6.12) берёт эффективное рабочее время даты по формуле выше. Остальное без изменений: шаг 15 минут, начало не раньше чем через 60 минут от текущего момента, горизонт сегодня … +30 дней, буфер только вокруг записей (не вокруг перерывов), услуга целиком внутри одного интервала, буфер вчерашней записи блокирует начало дня (D-80).
16. `POST /v1/public/masters/{slug}/bookings` под блокировкой бизнеса пересчитывает то же. Если выбранное время исчезло после того, как клиент загрузил слоты → `409 SLOT_UNAVAILABLE`, запись не создаётся.
17. Публичные ответы не меняются и никогда не говорят, почему время недоступно.

**Конфликты (существующие записи)**

18. Особый день и выходной никогда не отменяют, не переносят и не меняют записи (D-43).
19. `GET /v1/me/schedule-conflicts` считает по эффективному времени. Дата внутри выходного → `reason = day_off`. Иначе запись `[startsAt, endsAt)` не помещается целиком в один интервал (по особому дню или по неделе) → `reason = outside_working_hours`. Новых причин нет. Ручную запись вне часов по-прежнему можно создать.

**Что видит клиент на странице записи**

20. В дату с особыми часами клиент видит свободное время по этим часам: при сокращении вариантов меньше, при удлинении или открытом выходном дне недели — больше. Если вариантов нет, дата неактивна, как любая дата без слотов. Пометок «особые часы» и причин нет. Код web не меняется.

**Событие и тариф**

21. Успешный `PUT` пишет в `domain_events` событие `special_day.saved` с `properties = {breaks: <число перерывов>}`, без даты и времени (D-59). `DELETE` события не пишет.
22. Free и Pro — одинаково (D-45).

### Mobile

**Редактор даты** — тот же `DayEditorSheet`, что для дня недели, в «режиме даты» (прототип, состояния `editor`, `edited`, `off`, `error`)

23. Заголовок — дата с днём недели («24 dekabr, cümə axşamı»). Под ним строка `special_only_this_date`. Выключатель «İş günü» (`wh_working_day`); когда он выключен, видна подпись `special_closed_caption`, часы скрыты. Пара «İş saatları» (`wh_start` / `wh_end`), «Fasilələr · n/3» с добавлением и удалением, таймлайн дня, строка `special_usual` с недельным шаблоном этого дня недели. Изменённое значение показано рядом со старым, старое зачёркнуто.
24. Начальное состояние = эффективное состояние даты:
    - дата внутри многодневного выходного → только чтение: «İş günü» выключен, текст `special_in_vacation`, кнопок «Saxla» и «Adi qrafikə qaytar» нет;
    - однодневный выходной → «İş günü» выключен;
    - особый день → «İş günü» включён, его часы и перерывы;
    - иначе по неделе: рабочий день недели → включён с его часами; нерабочий → выключен.
25. Когда мастер включает «İş günü» на закрытой дате, часы заполняются так: часы этого дня недели, если он рабочий; иначе часы первого рабочего дня недели (понедельник → воскресенье); если рабочих дней нет — 10:00–19:00 без перерывов.
26. «Saxla» активна, только когда состояние отличается от начального и локальные проверки проходят (как в листе дня недели: `err_hours_order`, `wh_break_outside`, `wh_break_overlap`, не больше 3 перерывов — `wh_breaks_max`). Ответ `400 WORKING_HOURS_INVALID` показывается у поля или перерыва так же, как в листе дня недели.
27. Сохранение. Желаемое состояние сравнивается с недельным шаблоном T дня недели этой даты. T берётся из свежей недели: редактор при открытии перечитывает `GET /v1/me/working-hours`, «Saxla» ждёт ответа; чтение не удалось → T из последней известной недели (исправлено 24.12.2026, TECH-133). Уже показанные в редакторе обычные часы при этом не меняются. Каждый случай — **один запрос**:

    | Желаемое | Условие | Запрос |
    |---|---|---|
    | закрыто | T — нерабочий день | `DELETE /v1/me/special-days/{date}` (дата возвращается к шаблону; бывает, если был особый день или этот день недели только что сделали нерабочим на другом телефоне — тогда ответ `404`, правило 30) |
    | закрыто | T — рабочий день | `POST /v1/me/days-off` с `{"startDate": date, "endDate": date, "label": null}` (особый день сервер удалит сам) |
    | открыто, часы H | H совпадает с T (часы и все перерывы) | удалить исключение: `DELETE /v1/me/special-days/{date}` или `DELETE /v1/me/days-off/{id}` однодневного выходного |
    | открыто, часы H | H отличается от T или T нерабочий | `PUT /v1/me/special-days/{date}` с H (однодневный выходной сервер удалит сам) |

28. «Adi qrafikə qaytar» видна, когда у даты есть исключение (особый день или однодневный выходной). Она удаляет исключение тем же запросом, что строка 3 таблицы, но сначала спрашивает (решение PO 23.12.2026, D-250, по общему правилу D-226): время сразу открывается для онлайн-записи, как при удалении общего перерыва и выходного. Диалог — общий `ConfirmDialog` с поведением TECH-103, часть B:
    - исключение — особый день: `special_back_confirm`, `special_back_body` с датой («24 dekabr»), красная кнопка `special_back_action`;
    - исключение — однодневный выходной: тот же диалог, что в списке выходных: `days_off_delete_confirm`, `days_off_delete_body` с датой, красная кнопка `days_off_delete`;
    - под красной кнопкой — «Geri»: диалог закрывается, запроса нет, редактор остаётся с введёнными значениями;
    - запрос уходит из диалога: индикатор на красной кнопке, диалог во время запроса не закрывается, два нажатия дают один `DELETE`;
    - ошибка видна в диалоге (нет сети — `err_network`, `429` — `err_rate_limited`, остальное — `error_generic`), красная кнопка повторяет запрос; `404 NOT_FOUND` значит, что исключения уже нет, и считается успехом;
    - после успеха диалог и редактор закрываются, дальше правило 29.
29. После успешного запроса обновить кэш выходных и особых дней (он живёт сессию, как в UI-31). Если время могло сократиться (`PUT` особого дня, `POST` выходного, `DELETE` особого дня) — запросить `GET /v1/me/schedule-conflicts?from={date}&to={date}`: `total > 0` → существующий лист конфликтов UI-31 (`conflicts_title`, `conflicts_body`, чип `conflict_reason_outside` или `conflict_reason_day_off`); `total = 0` → тост: `special_saved` после `PUT`, если в профиле, который держит приложение, `bookingReadiness.ready = true` и дата не позже «сегодня + 30 дней» по Баку; при готовом профиле и более поздней дате — `special_saved_later`: онлайн-запись открывается только на 30 дней вперёд (TECH-175, пункт 1, 28.12.2026); во всех других случаях, и когда профиль не загружен, — `saved` (исправлено 23.12.2026, TECH-138). После `DELETE` выходного конфликтов не бывает — только тост `saved`.
30. Ошибки:
    - `409 DAY_OFF_OVERLAP` на `PUT` → обновить списки, лист переходит в режим только чтения с `special_in_vacation`;
    - `409 DAY_OFF_OVERLAP` на `POST` выходного → обновить списки, `err_day_off_overlap`;
    - `422 DAY_OFF_LIMIT` → `err_day_off_limit`, лист остаётся открытым;
    - `400 VALIDATION_ERROR {field: date, code: min}` (пока лист был открыт, по Баку наступил следующий день) → тост `err_day_off_past`, лист закрывается, списки обновляются;
    - `404 NOT_FOUND` на `DELETE` после «Saxla» → это успех: исключения у даты уже нет, она идёт по недельному шаблону. Лист закрывается, списки обновляются, дальше правило 29: проверка конфликтов после особого дня, тост `saved`; после однодневного выходного проверки нет, только тост `saved` (исправлено 24.12.2026, TECH-133; прочитано в коде и тестах `49ad69e`; раньше был `error_generic`). Известно и принято PO: сервер отвечает `404` и тогда, когда дата уже прошла или особый день на другом телефоне заменили выходным; мастер видит `saved`, а обновлённые списки показывают, что есть на самом деле;
    - `404 NOT_FOUND` на `PUT` или `POST` после «Saxla» → лист закрывается, списки обновляются, тост `error_generic`;
    - ошибки «Adi qrafikə qaytar» — в её диалоге (правило 28);
    - нет сети → `err_network`, лист остаётся открытым с введёнными значениями.

**Список «Xüsusi günlər»** — секция выходных в «İş qrafiki» получает заголовок `special_days_title` и показывает оба вида исключений

31. Один список, по первой дате: особый день — иконка часов, «24 dekabr, cümə axşamı» и `special_list_hours` («Xüsusi saatlar · 10:00 – 17:00»); однодневный выходной — «31 dekabr» и `special_list_closed` («Bütün gün bağlı»), с подписью, если она есть; диапазон — «1 – 5 yanvar» и подпись · «bütün gün bağlı», как в UI-31 (идущий — «Davam edir»). Пустой список → `special_days_empty` и существующая подсказка `days_off_empty_hint`.
32. Тап по особому дню → редактор даты. Тап по выходному, однодневному или диапазону, → существующий `DayOffEditorSheet` (UI-31); изменено решением D-216, раньше однодневный выходной открывал редактор даты. Отпуск-диапазон добавляется существующей кнопкой «İstirahət günü əlavə et» (`days_off_add`).
33. Если в `DayOffEditorSheet` выбранный диапазон покрывает даты с особыми часами, под датами видна подсказка `special_removed_by_day_off` с этими датами. Отдельного подтверждения нет.

**Календарь**

34. В неделе и месяце дата с особым днём получает свою отметку (маркер по прототипу), отличную от штриховки выходного (D-98). Метка для скринридера: «{дата}, `special_marker_a11y`».
35. У выбранной даты (сегодня или будущей) под заголовком дня — строка `wh_hours_label` («İş saatları») с эффективным временем: «10:00 – 17:00 · fasilə 13:00 – 15:00» и подписью `special_custom_hours` для особого дня; для закрытой даты — `special_list_closed`. У прошедших дат строки нет: прошедшие особые дни API не отдаёт.
36. Данные — `GET /v1/me/special-days`, `GET /v1/me/days-off`, `GET /v1/me/working-hours`. Приложение держит их всю сессию и перечитывает так (исправлено 24.12.2026, TECH-133; прочитано в коде `42ab8b2`):
    - все три — жест вниз в Календаре; повтор плашки и вернувшаяся сеть перечитывают то, что в ошибке;
    - особые дни и выходные — после каждого успешного сохранения или удаления, а также когда ответ нечитаем или потерян: сервер мог сохранить;
    - неделя — при каждом открытии «İş qrafiki» и возврате в приложение, пока он открыт; при открытии редактора даты; после неудачного сохранения недели; после «Saxla» на шаге часов онбординга. После успешного сохранения в «İş qrafiki» Календарь сразу показывает сохранённую неделю без нового запроса. Если неделя уже читается, открытие «İş qrafiki» или редактора второй запрос не отправляет;
    - само открытие Календаря и возврат в приложение на нём эти три списка не перечитывают, только записи;
    - перечитать не удалось → отметки дат остаются прежними, над строкой дня плашка `home_data_stale` с повтором, строка `wh_hours_label` скрыта до успешного чтения.

**Навигация**

37. Вход один: Təqvim → дата (сегодня или будущая) → строка «İş saatları» → кнопка `special_change` («Dəyiş») → редактор даты. У прошедшей даты строки и кнопки нет (правило 35).
38. В «İş qrafiki» список «Xüsusi günlər» служит для обзора и правки (правило 32). Добавить особую дату там нельзя; под списком подсказка `special_hint_calendar`, она называет Календарь.

Не выбрано (D-227): вариант A, вход кнопкой в «İş qrafiki» с переключателем «закрыто весь день / особые часы». Не делается, его тексты из таблицы убраны.

### Edge cases

| Случай | Ожидание |
|---|---|
| Сейчас 16:00, мастер ставит на сегодня конец 17:00 | `200`. Слотов на сегодня для услуги 60 минут нет: самое раннее начало 17:00 (через 60 минут), а день заканчивается в 17:00. Конфликты — только записи с `startsAt ≥ now` |
| Лист открыт в 23:59, «Saxla» нажата в 00:01 по Баку следующего дня | `400 VALIDATION_ERROR {field: date, code: min}`; mobile: тост `err_day_off_past`, лист закрыт |
| 00:05 25.12 по Баку = 20:05 24.12 UTC | `PUT` на 25.12 разрешён: «сегодня» считается по Asia/Baku, не по UTC |
| Вчерашняя запись 23:00–23:45, буфер 30 минут; особый день сегодня с 00:00 | Буфер блокирует время до 00:15; первый слот 00:15 (D-80) |
| Воскресенье нерабочее; особый день вс 11:00–15:00, услуга 60 минут | Слоты `11:00…14:00` (13 вариантов) |
| Пятница по неделе 10:00–18:00; особый день 10:00–20:00, услуга 60 минут | Последний слот `19:00` |
| Особый день, равный недельному шаблону (через API) | Сервер хранит его; mobile так не сохраняет (правило 27, строка 3) |
| Отпуск 20.12–05.01, `PUT` особого дня на 24.12 | `409 DAY_OFF_OVERLAP {conflictingDayOffId}` |
| Однодневный выходной «Bayram» 31.12, `PUT` особого дня на 31.12 | `200`; выходной 31.12 и его подпись удалены |
| Особый день 24.12, затем отпуск 20.12–05.01 | `201`; особый день 24.12 удалён. Если потом сократить отпуск до 20.12–23.12, 24.12 идёт по неделе |
| Особый день 24.12, затем меняются недельные часы четверга | 24.12 остаётся по особому дню |
| Запись 17:30–18:30 со статусом `cancelled` или `completed` вне новых часов | Не конфликт |
| Клиент загрузил слоты в 10:00, мастер сократил день в 10:05, клиент выбрал исчезнувшее время | `409 SLOT_UNAVAILABLE`, запись не создана |
| Четыре перерыва | `400 WORKING_HOURS_INVALID {reason: too_many_breaks}` |
| Часы 10:00–14:00, перерыв 12:30–15:00 | `400 WORKING_HOURS_INVALID {reason: break_outside_hours, breakIndex: 0}` |
| `end = "23:50"` | `400 WORKING_HOURS_INVALID {reason: not_on_grid}` |
| `end = "24:00"` | `400 VALIDATION_ERROR {field: end, code: pattern}` |
| Удаление аккаунта | Особые дни удаляются вместе с бизнесом (`ON DELETE CASCADE`), как выходные |

### ⚠️ Discrepancies / Open Questions

1. Устаревшие места — release-1 §3.2, §6.9, §6.12; D-49 «особых часов на дату в R1 нет»; Q-57; UI-31 и M-schedule (секция «İstirahət günləri») — записаны в задачу DOC-04 и здесь не правятся.
2. Закрыто (Tural, 23.12.2026, D-227): точка входа — из Календаря.
3. Закрыто (Nigar, 22.12): лист конфликтов — существующий лист UI-31 без новых текстов. Заголовок прототипа «Yeni saatlara düşməyən qeyd» и дата в родительном падеже («24 dekabrın») не делаются.
4. Закрыто (Nigar, 22.12): пометка «İş saatlarından kənar» на карточках записей в Календаре (состояние `custom` прототипа) до релиза 1 не добавляется.

### ✅ Acceptance Criteria

**Validation**
- [ ] Given today is 2026-12-22 in Asia/Baku, when `PUT /v1/me/special-days/2026-12-21`, then `400 VALIDATION_ERROR` with `details.fields[0] = {field: date, code: min}` and nothing is saved.
- [ ] Given today is 2026-12-22, when `PUT /v1/me/special-days/2027-12-22` (today + 365) with valid hours, then `200`; when `PUT /v1/me/special-days/2027-12-23` (today + 366), then `400 VALIDATION_ERROR {field: date, code: max}`.
- [ ] Given any master, when `PUT /v1/me/special-days/24-12-2026` or `/2026-02-30`, then `400 VALIDATION_ERROR {field: date, code: format}`.
- [ ] Given a body without `breaks`, when `PUT`, then `400 VALIDATION_ERROR {field: breaks, code: required}`.
- [ ] Given `"end":"24:00"`, when `PUT`, then `400 VALIDATION_ERROR {field: end, code: pattern}`.
- [ ] Given `{"start":"10:10","end":"17:00","breaks":[]}`, when `PUT`, then `400 WORKING_HOURS_INVALID` with `details.reason = not_on_grid` and `details.weekday = 4` for 2026-12-24.
- [ ] Given `{"start":"17:00","end":"10:00","breaks":[]}`, when `PUT`, then `400 WORKING_HOURS_INVALID {reason: start_not_before_end}`.
- [ ] Given 4 valid breaks, when `PUT`, then `400 WORKING_HOURS_INVALID {reason: too_many_breaks}`.
- [ ] Given hours 10:00–14:00 and a break 12:30–15:00, when `PUT`, then `400 WORKING_HOURS_INVALID {reason: break_outside_hours, breakIndex: 0}`.
- [ ] Given hours 10:00–17:00 and breaks 12:00–13:00 and 12:30–13:30, when `PUT`, then `400 WORKING_HOURS_INVALID {reason: break_overlap, breakIndex: 1}`.

**Core Logic**
- [ ] Given Thursday 10:00–19:00 with a break 13:00–14:00 by the week, when `PUT /v1/me/special-days/2026-12-24` with `{"start":"10:00","end":"17:00","breaks":[{"start":"13:00","end":"15:00"}]}`, then `200` with `date = "2026-12-24"` and the same hours and breaks.
- [ ] Given that special day, no appointments and a 60-minute service, when `GET /v1/public/masters/{slug}/slots` covers 2026-12-24, then the slots of that date are exactly `10:00…12:00` (9) and `15:00…16:00` (5).
- [ ] Given Sunday is non-working and a special day on a Sunday 11:00–15:00 without breaks, when slots for a 60-minute service are requested, then they are `11:00…14:00` (13).
- [ ] Given Friday 10:00–18:00 by the week and a special day 10:00–20:00, when slots for a 60-minute service are requested, then the last slot is `19:00`.
- [ ] Given a special day exists, when `PUT` is sent again with other hours, then it is replaced and `GET /v1/me/special-days` returns one item for that date.
- [ ] Given a special day on 2026-12-24, when `DELETE /v1/me/special-days/2026-12-24`, then `204` and the slots of that date follow the weekly hours again.
- [ ] Given a special day on 2026-12-24, when `PUT /v1/me/working-hours` changes Thursday, then the slots of 2026-12-24 still follow the special day.
- [ ] Given a single-date day off on 2026-12-31, when `PUT /v1/me/special-days/2026-12-31` with valid hours, then `200`, `GET /v1/me/days-off` no longer returns that day off, and the date has slots by the special hours.
- [ ] Given a day off 2026-12-20…2027-01-05, when `PUT /v1/me/special-days/2026-12-24`, then `409 DAY_OFF_OVERLAP` with `details.conflictingDayOffId` = that day off and nothing changes.
- [ ] Given a special day on 2026-12-24, when `POST /v1/me/days-off` with `{"startDate":"2026-12-20","endDate":"2027-01-05"}`, then `201` and `GET /v1/me/special-days` no longer contains 2026-12-24.
- [ ] Given a special day on 2026-12-28 and a day off 2026-12-20…2026-12-25, when `PATCH /v1/me/days-off/{id}` sets `endDate = 2026-12-30`, then `200` and the special day 2026-12-28 is deleted.
- [ ] Given a scheduled appointment, when a special day is saved or deleted, then its `status`, `startsAt`, `endsAt` and `updatedAt` stay the same.
- [ ] Given a scheduled appointment 17:30–18:30 on 2026-12-24 and a special day ending 17:00, when `GET /v1/me/schedule-conflicts?from=2026-12-24&to=2026-12-24`, then the item has `reason = outside_working_hours`.
- [ ] Given Sunday is non-working, a special day on Sunday 2026-12-27 and a scheduled appointment on it at 12:00, when the special day is deleted, then that appointment is a conflict with `reason = outside_working_hours`.
- [ ] Given a special day on 2026-12-21 and today 2026-12-22, when `GET /v1/me/special-days`, then it is not returned; when `DELETE /v1/me/special-days/2026-12-21`, then `404 NOT_FOUND`.
- [ ] Given a successful `PUT` with 1 break, then exactly one `domain_events` row `special_day.saved` with `properties = {"breaks": 1}` is written in the same transaction; a `DELETE` writes none.

**Error Handling**
- [ ] Given a client loaded the slots of 2026-12-24 before the master shortened the day, when the client books a time that is no longer free, then `409 SLOT_UNAVAILABLE` and no appointment is created.
- [ ] Given no special day on 2026-12-25, when `DELETE /v1/me/special-days/2026-12-25`, then `404 NOT_FOUND`.

**Security**
- [ ] Given master A has a special day on 2026-12-24, when master B calls `GET /v1/me/special-days`, then A's date is not returned; when B calls `DELETE /v1/me/special-days/2026-12-24` without an own special day, then `404 NOT_FOUND` and A's special day stays.
- [ ] Given any special day, when `GET /v1/public/masters/{slug}` or `/slots` is called, then the response has no hours, breaks or reasons of the special day, only free times.
- [ ] Given no access token, when any `/v1/me/special-days` endpoint is called, then `401 UNAUTHORIZED`.

**API Contract**
- [ ] Given breaks sent out of order, when `PUT` returns, then `SpecialDay.breaks` are sorted by `start` and the body matches the OpenAPI schema `SpecialDay`.
- [ ] Given special days on 2026-12-31 and 2026-12-24, when `GET /v1/me/special-days`, then `items` are sorted by `date` ascending.

**Mobile**
- [ ] Given the editor of 2026-12-24 opened without changes, then «Saxla» is disabled and the usual-hours line reads «Adi qrafik (cümə axşamı): 10:00 – 19:00 · fasilə 13:00 – 14:00».
- [ ] Given the master sets 10:00–17:00 and a break 13:00–15:00, then the old values are shown struck through, and on «Saxla» exactly one request `PUT /v1/me/special-days/2026-12-24` is sent with these values.
- [ ] Given a working weekday without exceptions, when «İş günü» is switched off and «Saxla» tapped, then exactly one request `POST /v1/me/days-off` with `{"startDate":"2026-12-24","endDate":"2026-12-24","label":null}` is sent.
- [ ] Given a special day, when the master edits the hours back to the weekly template and taps «Saxla», then `DELETE /v1/me/special-days/{date}` is sent instead of `PUT`.
- [ ] Given that `DELETE` answers `404 NOT_FOUND` (the exception is already gone, or the date never had one and the weekday was changed on another phone), then the toast is `saved`, the sheet closes and the lists are read again; given `404` on the `PUT` of «Saxla», then the toast is `error_generic`, the sheet closes and the lists are read again.
- [ ] Given a single-date day off, when «Adi qrafikə qaytar» is tapped, then the dialog `days_off_delete_confirm` with `days_off_delete_body` («24 dekabr») opens and no request is sent; when the red «Sil» is tapped, then exactly one `DELETE /v1/me/days-off/{id}` is sent, no conflicts request follows and the toast `saved` is shown.
- [ ] Given a special day on 2026-12-24, when «Adi qrafikə qaytar» is tapped, then the dialog `special_back_confirm` with `special_back_body` («24 dekabr») opens and no request is sent; when the red «Qaytar» is tapped, then exactly one `DELETE /v1/me/special-days/2026-12-24` is sent and the conflicts of that date are requested (rule 29).
- [ ] Given either dialog, when «Geri» is tapped, then nothing is sent and the editor keeps the entered values; when the red button is tapped twice in one frame, then one `DELETE` is sent; when the request fails, then the error is shown inside the dialog and the red button tries again.
- [ ] Given a date inside a multi-day day off, when the editor opens, then it is read-only with `special_in_vacation` and has no «Saxla».
- [ ] Given a saved special day and conflicts `total = 1`, then the UI-31 conflicts sheet lists the appointment with the chip «İş saatlarından kənar»; given `total = 0`, `bookingReadiness.ready = true` and the date not later than today + 30 days (Baku), then the toast `special_saved` is shown; given the same and a later date, then `special_saved_later` (TECH-175); given `total = 0` and the page not ready or the profile not loaded, then the toast `saved`.
- [ ] Given special days and days off, when «İş qrafiki» opens, then «Xüsusi günlər» shows both kinds in one list sorted by date, the special day as «Xüsusi saatlar · 10:00 – 17:00».
- [ ] Given a special day on 2026-12-24, when the Calendar shows that week or month, then 24 has the special-day marker; when 24 is selected, then the row reads «10:00 – 17:00 · fasilə 13:00 – 15:00» with `special_custom_hours`.
- [ ] Given a past date is selected in the Calendar, then there is no «İş saatları» row.
- [ ] When «Dəyiş» in the «İş saatları» row of today or a future date is tapped, then the date editor opens for that date. «İş qrafiki» has no control that adds custom hours; `special_hint_calendar` stands under the list «Xüsusi günlər» (rules 37, 38).
- [ ] Given the day-off sheet with a range that covers 2026-12-24 with special hours, then the hint `special_removed_by_day_off` names 24 dekabr.

### Definition of Done (mobile)

`flutter analyze` без ошибок. Widget-тесты: все 4 строки таблицы правила 27, режим только чтения, ошибки правила 30, список «Xüsusi günlər», отметка и строка Календаря. Golden-тесты редактора в режиме даты (`editor`, `edited`, `off`, `error`) — light и dark, ширина 320, масштаб шрифта 1.3. Строки только из AZ/RU/EN.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| GET | `/v1/me/special-days` | yes |
| PUT | `/v1/me/special-days/{date}` | yes |
| DELETE | `/v1/me/special-days/{date}` | yes |
| POST | `/v1/me/days-off` (удаляет особые дни диапазона) | yes |
| PATCH | `/v1/me/days-off/{dayOffId}` (то же) | yes |
| DELETE | `/v1/me/days-off/{dayOffId}` | yes |
| GET | `/v1/me/schedule-conflicts` | yes |
| GET | `/v1/me/working-hours` | yes |
| GET | `/v1/public/masters/{slug}/slots` | no |
| POST | `/v1/public/masters/{slug}/bookings` | no |

### Данные: миграция

Следующий свободный номер Flyway на момент merge (D-115: V1 не трогаем), `V{n}__special_days.sql`. Структура повторяет `working_days` / `working_breaks`:

```sql
CREATE TABLE special_days (
  business_id uuid        NOT NULL REFERENCES businesses (id) ON DELETE CASCADE,
  local_date  date        NOT NULL,
  start_time  time        NOT NULL,
  end_time    time        NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (business_id, local_date),
  CONSTRAINT special_days_grid CHECK (
        extract(minute FROM start_time)::int % 15 = 0 AND extract(second FROM start_time) = 0
    AND extract(minute FROM end_time)::int % 15 = 0 AND extract(second FROM end_time) = 0),
  CONSTRAINT special_days_order CHECK (start_time < end_time AND end_time <= '23:45')
);

CREATE TABLE special_day_breaks (
  id          uuid        PRIMARY KEY,
  business_id uuid        NOT NULL,
  local_date  date        NOT NULL,
  start_time  time        NOT NULL,
  end_time    time        NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT special_day_breaks_day FOREIGN KEY (business_id, local_date)
    REFERENCES special_days (business_id, local_date) ON DELETE CASCADE,
  CONSTRAINT special_day_breaks_grid CHECK (
        extract(minute FROM start_time)::int % 15 = 0 AND extract(second FROM start_time) = 0
    AND extract(minute FROM end_time)::int % 15 = 0 AND extract(second FROM end_time) = 0),
  CONSTRAINT special_day_breaks_order CHECK (start_time < end_time)
);

CREATE INDEX special_day_breaks_by_day ON special_day_breaks (business_id, local_date, start_time);
```

`PUT` = удалить строку даты (перерывы удалятся каскадом) и вставить заново, в одной транзакции под блокировкой бизнеса — как `PUT /v1/me/working-hours`. Правила «не больше 3 перерывов», «внутри часов», «без пересечений» проверяет приложение. Таблица `days_off` не меняется.

### 📎 Dependencies

- В `main`: PROFILE-03 (недельные часы и валидатор), PROFILE-05 (выходные, конфликты), BOOKING-01/02 (слоты, `ScheduleService.effectiveIntervals`, `ScheduleConflictService`), UI-24 (`DayEditorSheet`), UI-25 (Календарь), UI-31 (выходные, лист конфликтов, отметки).
- Переход mobile на новый день после полуночи (аудит Idrak №3, исправлен в ветке исправлений) — нужен для особого дня «на сегодня».

### 🚫 Out of Scope

- Особые часы на несколько дат сразу, повторяющиеся особые дни, «скопировать на другие даты».
- Работа через полночь.
- Пометка «İş saatlarından kənar» на карточках записей в Календаре: до релиза 1 не делается (вопрос 4, закрыт).
- Сообщения клиентам о смене часов (в R1 клиенту ничего не отправляем, D-32), автоматический перенос или отмена записей.
- Изменения страницы записи (web).

### Localization

Тексты из прототипа Aleksandra (RU/EN — из её таблицы COPY, кроме отмеченных) и новые ключи. Строки с пометкой «Sergei» — моё предложение, тексты утверждает Nigar.

| Key | AZ | RU | EN |
|---|---|---|---|
| `special_days_title` | Xüsusi günlər | Особые дни | Special days |
| `special_list_hours` | Xüsusi saatlar · {from} – {to} | Особые часы · {from} – {to} | Custom hours · {from} – {to} |
| `special_list_closed` | Bütün gün bağlı | Закрыто весь день | Closed all day |
| `special_usual` | Adi qrafik ({weekday}): {hours} | Обычный график ({weekday}): {hours} | Usual schedule ({weekday}): {hours} |
| `special_only_this_date` | Yalnız bu tarix üçün. Həftəlik qrafik dəyişmir | Только на эту дату. Недельный график не меняется | This date only. Your weekly schedule stays the same |
| `special_custom_hours` | Bu tarix üçün xüsusi saatlar | Особые часы на этот день | Custom hours for this day |
| `special_change` | Dəyiş | Изменить | Change |
| `special_back_to_usual` | Adi qrafikə qaytar | Вернуть обычный график | Back to usual schedule |
| `special_back_confirm` (Nigar) | Adi qrafikə qaytarılsın? | Вернуть обычный график? | Return to the usual schedule? |
| `special_back_body` (Nigar) | {date} üçün xüsusi qrafik silinəcək, adi iş qrafiki qayıdacaq. Online qeyd üçün vaxtlar da buna uyğun dəyişəcək. Mövcud qeydlər dəyişməyəcək. | Особый график на {date} удалится, вернётся обычный. Время для онлайн-записи изменится вместе с ним. Существующие записи не изменятся. | The special schedule for {date} will be deleted and your usual schedule applies again. Times for online booking change with it. Existing appointments will not change. |
| `special_back_action` (Nigar) | Qaytar | Вернуть | Return |
| `special_closed_caption` | Bu tarix bütün gün bağlı — online qeyd yoxdur | Эта дата закрыта весь день — онлайн-записи нет | Closed all day on this date — no online booking |
| `special_saved` | Yadda saxlanıldı. Online qeyd yeni saatlarla açıqdır | Сохранено. Онлайн-запись открыта по новым часам | Saved. Online booking is open with the new hours |
| `special_saved_later` (TECH-175) | Yadda saxlanıldı. Bu tarix üçün online qeyd 30 gün əvvəl açılacaq | Сохранено. Онлайн-запись на эту дату откроется за 30 дней до неё | Saved. Online booking for this date opens 30 days before it |
| `special_hint_calendar` | Bir günün saatlarını dəyişmək üçün Təqvimdə həmin günü açın | Чтобы изменить часы одного дня, откройте этот день в Календаре | To change one day's hours, open that day in Calendar |
| `special_in_vacation` (Sergei) | Bu tarix istirahət günlərinə daxildir: {range}. Dəyişmək üçün İş qrafiki → Xüsusi günlər bölməsində onu açın | Эта дата входит в выходные: {range}. Чтобы изменить, откройте их в «График работы» → «Особые дни» | This date is part of your days off: {range}. To change it, open them in Work schedule → Special days |
| `special_removed_by_day_off` (Sergei) | Bu tarixlərdəki xüsusi saatlar silinəcək: {dates} | Особые часы на эти даты будут удалены: {dates} | Custom hours on these dates will be removed: {dates} |
| `special_days_empty` (Sergei) | Hələ xüsusi gün yoxdur | Особых дней пока нет | No special days yet |
| `special_marker_a11y` | xüsusi saatlar | особые часы | custom hours |

Существующие ключи без изменений: `wh_hours_label`, `wh_working_day`, `wh_start`, `wh_end`, `wh_breaks_count`, `wh_breaks_max`, `wh_add_break`, `wh_break_outside` («Fasilə iş saatlarının içində olmalıdır»), `wh_break_overlap`, `err_hours_order`, `saved`, `days_off_selected_day`, `days_off_empty_hint`, `days_off_delete_confirm`, `days_off_delete_body`, `days_off_delete`, `back` («Geri»), `err_rate_limited`, `err_day_off_past`, `err_day_off_overlap`, `err_day_off_limit`, `error_generic`, `err_network`, `conflicts_title`, `conflicts_body`, `conflict_reason_outside`, `conflict_reason_day_off`. Даты — на языке приложения: AZ «24 dekabr, cümə axşamı», RU «24 декабря, четверг», EN «24 December, Thursday»; время `HH:mm` по Баку.
