## 🎫 TASK: [FB-13] Незакрытые прошедшие записи на Главной, цена при «Tamamlandı», «Məbləğ» только по завершённым

Статус: принято PO 23.12.2026 (D-212); работа разбита на FB-13a (цена при завершении, делается сейчас) и FB-13b (блок по варианту, который выберет Tural) · Автор: Sergei · 22.12.2026
Источник: замечание Tural №6/№7 на приёмке 22.12 («деньги в балансе только после Tamamlandı»); аудит Idrak 22.12 №2, №4, №5, №9; решения Tural 22.12 19:32: блок прошедших незакрытых записей на Главной с закрытием одним нажатием; цену можно поправить при «Tamamlandı»; цену завершённой записи можно менять, отмена окончательна.
Исполнители (предложение): backend — **готово в PR #200** (ветка `fix/AUD-02-backend`, Rufat) · mobile **Ivan** · дизайн **Aleksandra**: два варианта блока, выбирает Tural (D-149) — A «список в блоке», до 3 строк (рекомендация Aleksandra), и B «одна карточка за раз» со счётчиком «1/3» (прототип `docs/design/prototypes/aud-22-12/unclosed.html`, ветка `design/AUD-07-variants`); лист цены — один вариант · QA **Idrak**.
Сложность: backend **готово**, mobile **M**.
OpenAPI: контракт цены описан в PR #200 (`ChangeStatusRequest.priceAmount`, описания `PATCH /v1/appointments/{appointmentId}` и `POST …/status`); эта ветка эти строки не меняет. Ниже — тот же контракт словами.

### Решение PO (D-212, 23.12.2026)

1. **Разбивка.** Tural ещё не выбрал вид блока (вариант A или B), а лист цены в обоих вариантах один и тот же. Поэтому задача делится на две.
   - **FB-13a — делается сейчас, в сборку приёмки:** цена при завершении в карточке записи (Flow B из карточки), правка цены завершённой записи (Flow C), лист цены (правила 21–23), обновление экранов (правило 24), подмена сервера в приложении принимает `priceAmount` в смене статуса и в `PATCH` завершённой записи. Критерии приёмки: раздел **Mobile**, пункты про лист цены и про «Məbləğ» после завершения в Календаре.
   - **FB-13b — после выбора Tural:** вид блока «Bağlanmamış qeydlər» (правила 13–20), меню «⋯», «Geri al», глубина 30 дней, «Hamısı (n)». До выбора блок остаётся в базовом виде из PR #201 (7 дней, без «Hamısı»).
   - Правила 9–12 («Məbləğ» только по завершённым) уже в сборке приёмки.
2. **Слова.** Цена одной записи в приложении называется «Qiymət» (строка в карточке записи, форма записи, форма услуги), «Məbləğ» — сумма за день на Главной. Поэтому действие называется «Qiyməti dəyiş», а не «Məbləği dəyiş»; поле листа — существующий `MoneyField` с подписью «Qiymət». Отдельные ключи `appt_price_label` и `err_price_invalid` не заводятся.
3. **Лист цены** (вид — прототип `unclosed.html`, состояние `price`, одинаков в A и B): заголовок; строка «клиент · услуга · дата, время начала» (дата — как в «Tarixçə» клиента, время конца не пишется; ключи `date_today` и `date_yesterday` появятся в FB-13b); поле цены; подсказка `appt_price_hint` под полем; кнопка. При завершении кнопка показывает сумму: «Tamamla · 25 ₼»; при неверном значении — «Tamamla» без суммы, неактивна. Строки «Xidmətin qiyməti: 45 ₼» из прототипа нет: цена записи могла быть изменена ещё в форме, а услуга — удалена.
4. **Завершение из карточки записи** всегда идёт через лист (одно лишнее нажатие): мастер видит сумму, которая попадёт в доход, и может её поправить. Закрытие одним нажатием остаётся в блоке на Главной.
5. **Где «Qiyməti dəyiş» в карточке завершённой записи** — сама строка «Qiymət»: справа от суммы карандаш, нажимается вся строка, отдельной кнопки нет. Правила вида — раздел «Вид» ниже (D-213).
6. Русский текст `appt_complete` в приложении — «Завершено»; таблица ниже приведена к нему.
7. **Вид принят PO (D-213, 23.12.2026):** один вариант Aleksandra, раздел «Вид» ниже. Отличия от прежнего текста задачи: подсказка `appt_price_hint` сокращена до одного предложения; в строке контекста только время начала; закрытие листа с изменённой ценой спрашивает подтверждение (`confirmUnsaved`); ошибка запроса не о поле показывается строкой внутри листа, а не SnackBar; после «Saxla» карточка записи остаётся открытой с новой суммой.

### Вид (Aleksandra, 23.12.2026; принято PO, D-213)

Источник: эскизы `/mnt/project-files/design/batch7/batch7.html` (`fb13a_price_row.png`, `fb13a_price_sheet.png`); это HTML-эскизы, не снимки приложения. Пути к коду — от `apps/mobile/lib/`.

**А. «Qiyməti dəyiş» в карточке завершённой записи**

1. **Место.** Действие — сама строка «Qiymət» в `features/calendar/presentation/widgets/appointment_detail_sheet.dart` (`_Row`): справа от суммы карандаш, нажимается вся строка. Отдельной кнопки внизу нет. Причина: правка стоит рядом с тем, что меняет; нижние кнопки «Gözlənilir et» и «Gəlmədi» меняют статус, цена к ним не относится; высота листа не растёт; карандаш в этом листе уже означает правку («Redaktə et»).
2. **Когда.** Только статус `completed`. В остальных статусах строка прежняя: без карандаша и не нажимается.
3. **Состав строки.** Подпись `bodyMd` / `textSecondary` и сумма `labelLg` / `textPrimary` не меняются. После суммы отступ `AppSpace.s2` (8), затем `LucideIcons.pencil`, размер `AppSize.iconSm` (16), цвет `tokens.textAccent`. Карандаш у правого края строки, сумма сдвигается влево на 24.
4. **Зона нажатия.** Вся ширина строки, высота не меньше `AppSize.touchTargetMin` (44, в `_Row` уже есть). Отклик — `InkWell`; если отклика на материале листа не видно, строка оборачивается в прозрачный `Material`.
5. **Занято** (`_busy`): нажатие отключено, карандаш с прозрачностью 0.6, как у `_Btn`.
6. **Скринридер.** Строка — одна кнопка, вложенные подписи исключены: «Qiymət: 45 ₼. Qiyməti dəyiş» (`appt_row_price`, сумма, `appt_change_price`). Новых ключей нет.
7. **Темы.** Контраст карандаша к фону листа: светлая 6.18:1, тёмная 6.73:1 (нужно 3:1).
8. **Ширина 320, текст ×2.** Строка «45 ₼» с карандашом помещается в одну строку. Карандаш не увеличивается. Длинная сумма переносится внутри своего `Expanded`, без многоточия.
9. **После «Saxla».** Лист цены закрывается, карточка остаётся открытой с новой суммой. Отдельного сообщения нет.

**Б. Лист цены** (один для завершения и для правки)

10. **Каркас** — как `features/services/presentation/service_edit_sheet.dart`: фон `bgSurface`, верхние углы 24, шапка 52 с ✕ (`tooltip: close`), прокручиваемая середина, низ с линией `borderDefault`, отступ под клавиатуру. Полоски-ручки нет, `enableDrag: false`, как в листе услуги.
11. **Заголовок** `titleLg` / `textPrimary`: «Qeydi tamamla» или «Qiyməti dəyiş». При крупном тексте переносится; высота 52 — минимальная, не фиксированная.
12. **Строка контекста:** «Aysel Hüseynova · Pedikür · 22 Dekabr, 10:00» — имя клиента, услуга, дата и время начала (без времени конца). Стиль `bodySm` / `textSecondary`, перенос без ограничения строк и без многоточия. Дата — `CalendarLabels.dayMonth`, время — `formatBakuTime(startsAt)`, как в «Tarixçə» клиента.
13. **Отступы.** По бокам `AppSpace.s5` (20); от шапки до контекста `s2` (8); от контекста до поля `s4` (16); под подсказкой до линии `s5` (20); низ `s5, s3, s5, s5`.
14. **Поле** — `MoneyField` без изменений вида. Нужен один необязательный параметр для текста помощи: сейчас `price_range_help` в нём зашит. По умолчанию остаётся диапазон, формы записи и услуги не меняются.
15. **Подсказка** `appt_price_hint` — обычный `help` поля: `labelSm` / `textSecondary`, отступ `s2` от поля. Ошибка встаёт на её место (`labelSm` / `statusError`, значок 16, рамка 2).
16. **Кнопка** — `PrimaryButton` (56, `accentFill`), без галочки.
    - Завершение: «Tamamla · 25 ₼», сумма через `formatMoney`. При неверном значении — «Tamamla», неактивна.
    - Правка: «Saxla», неактивна, пока цена не отличается от текущей.
    - Идёт запрос: индикатор в кнопке, поле `readOnly`, ✕ неактивен, лист не закрывается.
17. **Ошибка запроса не о поле** (сеть и прочее): строка над кнопкой, как в листе услуги: `circleAlert` 16 и `labelSm` / `statusError`, `liveRegion`. SnackBar не использовать: он рисуется под листом.
18. **Фокус.** Клавиатура сама не открывается: при завершении цена чаще верна и нужно одно нажатие.
19. **Закрытие.** ✕, нажатие мимо, «Назад»: цена не менялась — закрыть сразу; менялась — `confirmUnsaved`, как в других листах с полями.
20. **320, текст ×2.** Заголовок, контекст и подсказка переносятся, середина прокручивается, поле и кнопка растут по высоте. «Tamamla · 10 000 ₼» занимает две строки; число и «₼» не разрываются (неразрывный пробел в `formatMoney`).

Не проверено дизайнером: Flutter не запускался (ширина 320 и текст ×2 проверены в HTML с Inter в Chrome); RU и EN на эскизах не рисовались; VoiceOver и TalkBack не проверялись; контраст посчитан по значениям из `tokens.dart`.

### Context

«Məbləğ» на Главной сейчас считает все записи дня, кроме отменённых, — это выглядит как уже заработанные деньги, хотя клиент ещё не пришёл. После того как «Məbləğ» будет считать только «Tamamlandı», прошедшие и не отмеченные записи выпадут из денег, а Главная их сейчас вообще не показывает (список «Gözləyən qeydlər» — только будущие). Ещё клиент часто платит другую сумму (скидка, доплата), а поправить цену можно только через возврат статуса.

### User stories

1. Как мастер, я вижу на Главной «Məbləğ» — сумму только завершённых сегодня записей.
2. Как мастер, я вижу на Главной блок прошедших записей, которые я не отметила, и закрываю каждую одним нажатием «Tamamlandı».
3. Как мастер, при «Tamamlandı» в карточке записи я вижу цену и могу её поправить перед подтверждением.
4. Как мастер, я могу поправить цену уже завершённой записи.
5. Как мастер, я не могу вернуть отменённую запись (отмена окончательна, как сейчас).

### Scope

1. Backend (PR #200): необязательное поле `priceAmount` в `POST /v1/appointments/{id}/status`; `PATCH` завершённой записи только с `priceAmount`.
2. Mobile Главная: «Məbləğ» = только `completed`; новый блок «Bağlanmamış qeydlər».
3. Mobile Календарь: итог дня = только `completed` (одна функция суммы с Главной).
4. Mobile карточка записи: лист «Tamamlandı» с ценой; для `completed` — действие «Qiyməti dəyiş».
5. Обновление всех экранов после смены статуса или цены (аудит Idrak №2).

### Flow

**A. Закрыть одним нажатием (Главная):**
1. Главная загружает `GET /v1/appointments?from={today−30}&to={today}&status=scheduled` и оставляет записи с `endsAt ≤ now`.
2. Блок «Bağlanmamış qeydlər (2)»: строки «Dünən 18:00 · Aysel · Manikür · 20 ₼» с кнопкой «Tamamlandı» и меню «⋯».
3. Тап «Tamamlandı» → `POST /v1/appointments/{id}/status {"status":"completed"}` → `200` → строка исчезает, снэкбар «Tamamlandı · 20 ₼» с «Geri al» (5 с). «Geri al» → `POST …/status {"status":"scheduled"}`.
4. Если запись была сегодняшней — «Məbləğ» растёт на 20 ₼ сразу после `200`.

**B. Цена при завершении (карточка записи или «⋯ → Qiyməti dəyiş və tamamla»):**
1. «Tamamlandı» → лист «Qeydi tamamla»: строка «клиент · услуга · дата, время начала», поле «Qiymət» с ценой записи (`20.00` → показывается `20`), под полем подсказка `appt_price_hint`, кнопка «Tamamla · 20 ₼» (сумма в кнопке повторяет поле).
2. Мастер меняет на `25` → «Tamamla · 25 ₼» → `POST …/status {"status":"completed","priceAmount":"25.00"}` → `200`, `priceAmount = "25.00"`.
   Цена с кнопки отправляется всегда, даже если мастер её не менял (D-223; до 23.12.2026 неизменённая цена не отправлялась). Причина: цена на сервере может отличаться от той, что видит этот телефон, — ответ на прошлую отправку потерялся или цену изменили на втором телефоне; записаться должна сумма, которую мастер видит на кнопке.

**C. Поправить цену завершённой записи:** карточка `completed` → строка «Qiymət» с карандашом (метка для скринридера «Qiyməti dəyiş») → тот же лист с заголовком «Qiyməti dəyiş» и кнопкой «Saxla» (активна, когда цена верна и отличается от текущей) → `PATCH /v1/appointments/{id} {"priceAmount":"30.00"}` → `200`. Лист закрывается, карточка записи остаётся открытой с новой суммой.

### Business Rules

**Backend (как сделано в PR #200)**

1. `ChangeStatusRequest` получает необязательное поле `priceAmount` (`Money`: строка `^\d{1,5}(\.\d{1,2})?$`, 0.00–10000.00).
2. `priceAmount` с `status` ≠ `completed` → `400 VALIDATION_ERROR {field: priceAmount, code: format}`, ничего не меняется. Проверка идёт до проверки перехода: `{"status":"cancelled","priceAmount":"10.00"}` всегда `400`.
3. Неверная сумма: не по шаблону → `{field: priceAmount, code: pattern}`; больше 10000 → `{field: priceAmount, code: max}`.
4. Переход в `completed` (из `scheduled`, только если `startsAt ≤ now`, или из `no_show`) с `priceAmount`: статус и цена меняются в одной транзакции; пишется одно событие `appointment.status_changed` (как сейчас, без суммы). Недопустимый переход → `409 INVALID_STATUS_TRANSITION`, цена не меняется.
5. Запись уже `completed` + `{"status":"completed","priceAmount":"30.00"}` → `200`, меняется только цена (`updatedAt`), события нет. Без `priceAmount` — `200` без изменений.
6. `PATCH /v1/appointments/{id}` для `completed`: тело только с `priceAmount` (`allowOverlap` игнорируется) → `200`, меняется только цена, события нет. Любое другое поле в теле → `409 APPOINTMENT_NOT_EDITABLE`. `no_show` и `cancelled` → `409 APPOINTMENT_NOT_EDITABLE` (как сейчас). `scheduled` — как сейчас.
7. Отмена окончательна: из `cancelled` любой переход → `409 INVALID_STATUS_TRANSITION`.
8. `totalSpentAmount` клиента (сумма `completed`) пересчитывается сам (вычисляемое поле).

**Mobile: деньги**

9. «Məbləğ» (Главная, «Bu gün») = сумма `priceAmount` записей со `status = completed` и `startsAt` в сегодняшней дате по Asia/Baku. Запись вчерашней даты, закрытая сегодня, в сегодняшнюю сумму **не** входит.
10. «Qeydlər» (счётчик рядом) — без изменений: записи сегодняшней даты со статусом ≠ `cancelled`.
11. Итог дня в Календаре = та же функция, что правило 9, для выбранной даты. Карточка клиента не меняется (уже считает `completed`).
12. Формат суммы: `₼` после числа, без копеек, если они `00` («20 ₼», «22,50 ₼» в AZ/RU, «22.50 ₼» в EN).

**Mobile: блок «Bağlanmamış qeydlər»** (D-144, D-145)

Правила 14–16 описывают вариант A. Если Tural выберет B, меняется только раскладка: одна карточка «Nəticəni qeyd edin» со счётчиком «{i}/{n}» и кнопками «Tamamlandı», «Gəlmədi», «⋯»; после действия показывается следующая запись. Выборка (правило 13), закрытие по одной записи, «Geri al», перезагрузка и лист цены — те же.

13. В блок попадают записи со `status = scheduled`, `endsAt ≤ now`, `startsAt` не раньше `today − 30` дней (Asia/Baku). Сортировка — сначала самые свежие (`startsAt` по убыванию).
14. Блок показывается над «Gözləyən qeydlər», только если есть хотя бы одна такая запись. Скрыть блок без закрытия записей нельзя.
15. Видно до 3 строк; если больше — ссылка «Hamısı ({n})» открывает экран со всем списком (те же строки).
16. Строка: дата/время («Bu gün 11:00», «Dünən 18:00», «20 dekabr 15:30»), имя клиента, услуга, цена; кнопка «Tamamlandı» (44 pt) и меню «⋯»: «Qiyməti dəyiş və tamamla» (Flow B), «Gəlmədi», «Ləğv et» (с подтверждением, как в карточке), «Aç» (карточка записи). Тап по строке = «Aç».
17. «Tamamlandı» в строке отправляет запрос без `priceAmount` и сразу убирает строку (оптимистично). При реализации FB-13b решить заново с учётом D-223: если в строке показана сумма, отправлять её. Ошибка → строка возвращается, тост `error_generic`; `409 INVALID_STATUS_TRANSITION` → перезагрузка блока.
18. «Geri al» (5 с) возвращает `scheduled`; строка возвращается в блок.
19. Перезагрузка блока: при открытии Главной, возврате приложения из фона, pull-to-refresh и после любой смены статуса или цены на любом экране.
20. Записи старше 30 дней в блок не попадают, остаются в Календаре со статусом «Gözlənilir».

**Mobile: лист цены**

21. Поле цены — существующий `MoneyField` (как в форме записи и в форме услуги): подпись «Qiymət», цифровая клавиатура с разделителем, знак «₼» в поле; запятая и точка принимаются как разделитель, больше двух знаков после разделителя поле не принимает (в запрос всегда точка и 2 знака: `25` → `"25.00"`, `22,5` → `"22.50"`). Под полем вместо диапазона — подсказка `appt_price_hint`.
22. Пустое поле → `err_price_required` под полем; значение вне 0–10000 → `price_range_help` в виде ошибки (как в форме записи). В обоих случаях кнопка листа неактивна. `0` разрешён.
23. Ответ `400 VALIDATION_ERROR {field: priceAmount}` → `price_range_help` в виде ошибки под полем, лист остаётся открытым.

**Обновление экранов**

24. После успешной смены статуса или цены приложение обновляет все экраны с записями: Главную (сумма, счётчик, оба списка), Календарь (все загруженные диапазоны), карточку и список клиентов.

25. Free и Pro — одинаково (D-45).

### Edge cases

| Случай | Ожидание |
|---|---|
| Запись сегодня 11:00–12:00, сейчас 11:30 | Не в блоке (ещё идёт), «Tamamlandı» в карточке уже доступна (`startsAt ≤ now`) |
| Запись 23:30–00:30, сейчас 00:10 | Не в блоке до 00:30; в сумму попадёт дата 23:30 (вчера) |
| Полночь, приложение в фоне | При возврате «сегодня» пересчитывается по Asia/Baku (аудит Idrak №3) |
| `{"status":"no_show","priceAmount":"10.00"}` | `400 {field: priceAmount, code: format}` |
| `{"status":"completed","priceAmount":"25.00"}` для будущей `scheduled` | `409 INVALID_STATUS_TRANSITION`, цена прежняя |
| `{"status":"completed","priceAmount":"25.00"}` для `cancelled` | `409 INVALID_STATUS_TRANSITION` |
| `{"status":"completed","priceAmount":"25"}` | `200`, ответ `"25.00"` |
| `{"status":"completed","priceAmount":25}` | `400 VALIDATION_ERROR {field: priceAmount}` (строгие типы) |
| `PATCH {"priceAmount":"30.00","notes":"x"}` для `completed` | `409 APPOINTMENT_NOT_EDITABLE` |
| `PATCH {"priceAmount":"30.00"}` для `no_show` | `409 APPOINTMENT_NOT_EDITABLE` |
| Завершена с 20 ₼, потом «Gəlmədi» | Из «Məbləğ» уходит 20 ₼; цена в записи остаётся 20.00 |
| 45 незакрытых записей | 3 строки + «Hamısı (45)» |
| Нет сети при «Tamamlandı» | Строка возвращается, тост `err_network` |
| Лист цены: нет сети при «Tamamla» или «Saxla» | Лист остаётся открытым, над кнопкой строка с ошибкой, введённая цена на месте |
| Лист цены: сервер ответил `409` (запись изменили на другом устройстве) | Лист закрывается, записи обновляются, в карточке текст ошибки (свои тексты для `409` — TECH-73) |
| Лист цены закрывают с изменённой ценой | Вопрос `confirmUnsaved`; без изменений лист закрывается сразу |

### ⚠️ Discrepancies / Open Questions

1. `specs/screens/M1-home-r1.md` п. 2 и `specs/tasks/R1/UI-25-mobile-calendar-home-integration.md` (Home «sum of non-cancelled», rule 2, AC) противоречат решению: исправить на «только completed».
2. Решено (D-145): «закрыть одним нажатием» = отметить одну **запись** «Tamamlandı» одним нажатием; кнопок «закрыть все» и «скрыть блок» нет; глубина 30 дней; видно 3 строки и «Hamısı (n)». В базовом виде PR #201 пока 7 дней и без «Hamısı» — выравнивается в этой задаче.
3. Вариант блока (A или B) — выбор Tural, вопрос уже задан.

### ✅ Acceptance Criteria

**Validation**
- [ ] When `POST /v1/appointments/{id}/status {"status":"cancelled","priceAmount":"10.00"}`, then `400 VALIDATION_ERROR {field: priceAmount, code: format}` and the appointment is unchanged.
- [ ] When `priceAmount` is `"1.234"` → `{field: priceAmount, code: pattern}`; `"10000.01"` → `{code: max}`; `25` (number) → `400 VALIDATION_ERROR {field: priceAmount}`.

**Core Logic**
- [ ] Given a past `scheduled` appointment with `priceAmount "20.00"`, when `{"status":"completed","priceAmount":"25.00"}`, then `200`, `status = completed`, `priceAmount = "25.00"`, one `appointment.status_changed` event.
- [ ] Given a `completed` appointment, when `{"status":"completed","priceAmount":"30.00"}`, then `200`, `priceAmount = "30.00"`, no new event.
- [ ] Given a `completed` appointment, when `PATCH {"priceAmount":"30.00"}`, then `200`, `priceAmount = "30.00"`, no event; with `allowOverlap: true` added — the same.
- [ ] Given a `completed` appointment, when `{"status":"completed"}`, then `200` and nothing changes.
- [ ] Given a `no_show` appointment, when `{"status":"completed","priceAmount":"15.00"}`, then `200` with both changed.
- [ ] Given a future `scheduled` appointment, when `{"status":"completed","priceAmount":"25.00"}`, then `409 INVALID_STATUS_TRANSITION` and `priceAmount` unchanged.
- [ ] After a price change of a completed appointment, the client's `totalSpentAmount` reflects the new price.

**Error Handling**
- [ ] Given a `cancelled` appointment, when `{"status":"completed","priceAmount":"25.00"}`, then `409 INVALID_STATUS_TRANSITION`.
- [ ] Given a `completed` appointment, `PATCH` with `priceAmount` and any other field → `409 APPOINTMENT_NOT_EDITABLE`, nothing changes.
- [ ] Given a `no_show` or `cancelled` appointment, `PATCH {"priceAmount":"30.00"}` → `409 APPOINTMENT_NOT_EDITABLE`.

**Security**
- [ ] A status or `PATCH` request for another master's appointment → `404 NOT_FOUND`.

**API Contract**
- [ ] `ChangeStatusRequest` has optional `priceAmount` (`Money`); responses are the full `Appointment` (PR #200).

**Mobile**
- [ ] Given today: completed 20 ₼, scheduled 30 ₼, no_show 15 ₼, cancelled 50 ₼, then «Məbləğ» = «20 ₼» and «Qeydlər» = 3.
- [ ] The Calendar day total for the same date = «20 ₼».
- [ ] Given yesterday 18:00 `scheduled` and today 09:00–10:00 `scheduled` (now 11:00), then the block «Bağlanmamış qeydlər» lists both, today first.
- [ ] An appointment of 31 days ago with `status = scheduled` is not in the block.
- [ ] When «Tamamlandı» is tapped in the block, then the request body is `{"status":"completed"}`, the row disappears and the snackbar shows «Tamamlandı · 20 ₼» with «Geri al»; «Geri al» sends `{"status":"scheduled"}` and the row returns.
- [ ] When the block has 0 items, it is not shown.
- [ ] When the price sheet value is changed from 20 to «22,5», then the request has `"priceAmount":"22.50"`; when unchanged, `priceAmount` is absent.
- [ ] Given a `completed` appointment with 20 ₼, when «Qiyməti dəyiş» is opened, then «Saxla» is disabled until the value differs; when 30 is entered and «Saxla» tapped, then exactly one request `PATCH /v1/appointments/{id}` with the body `{"priceAmount":"30.00"}` is sent and the card shows «30 ₼».
- [ ] Given the completion sheet with 20 ₼, when 25 is typed, then the button reads «Tamamla · 25 ₼».
- [ ] When the price field is empty, then the sheet button is disabled and `err_price_required` is shown; when the value is above 10000, then the button is disabled and `price_range_help` is shown as the error.
- [ ] When an appointment is completed in the Calendar, then returning to Home shows the new «Məbləğ» without pull-to-refresh.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| GET | `/v1/appointments` | yes |
| PATCH | `/v1/appointments/{appointmentId}` | yes |
| POST | `/v1/appointments/{appointmentId}/status` | yes |

### Данные

Миграции нет. `appointments.price_amount` уже хранит снимок цены (`numeric(10,2)`, 0–10000).

### 📎 Dependencies

APPT-01, UI-25 — в `main`; backend цены — PR #200 (mobile строится поверх его ветки или после merge). Пересчёт «сегодня» при возврате из фона (аудит Idrak №3) — отдельная задача Ivan, желательно в той же ветке.

### 🚫 Out of Scope

- Автоматическое завершение записей (D-41: в R1 нет).
- Массовое «закрыть все».
- Способ оплаты, чаевые, частичная оплата.
- Аналитика доходов за неделю/месяц.

### Localization

Поле цены, пустое значение и значение вне диапазона используют существующие ключи приложения без изменений: `service_price` («Qiymət»), `err_price_required` («Qiymət daxil edin»), `price_range_help` («0 – 10 000 ₼»), `save` («Saxla»).

| Key | AZ | RU | EN |
|---|---|---|---|
| `home_unclosed_title` (FB-13b) | Bağlanmamış qeydlər ({n}) | Незакрытые записи ({n}) | Unclosed appointments ({n}) |
| `home_unclosed_hint` (FB-13b) | Nəticəni qeyd edin ki, məbləğ düzgün olsun | Отметьте результат, чтобы сумма была верной | Mark the result so the amount is right |
| `home_unclosed_all` (FB-13b) | Hamısı ({n}) | Все ({n}) | All ({n}) |
| `appt_complete` (есть в приложении, не меняется) | Tamamlandı | Завершено | Completed |
| `appt_complete_with_price` (FB-13b) | Qiyməti dəyiş və tamamla | Изменить цену и завершить | Change price and complete |
| `appt_change_price` | Qiyməti dəyiş | Изменить цену | Change price |
| `appt_complete_sheet_title` | Qeydi tamamla | Завершить запись | Complete appointment |
| `appt_price_hint` | Dəyişiklik yalnız bu qeydə aiddir | Изменение касается только этой записи | The change applies to this appointment only |
| `appt_complete_cta` | Tamamla | Завершить | Complete |
| `appt_complete_cta_amount` | Tamamla · {amount} | Завершить · {amount} | Complete · {amount} |
| `appt_completed_snack` (FB-13b) | Tamamlandı · {amount} | Завершено · {amount} | Completed · {amount} |
| `undo` (FB-13b) | Geri al | Отменить | Undo |
| `date_yesterday` (FB-13b) | Dünən | Вчера | Yesterday |
| `date_today` (FB-13b) | Bu gün | Сегодня | Today |
