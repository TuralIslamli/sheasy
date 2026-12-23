## 🎫 TASK: [TECH-122] На телефоне приложение только вертикальное

Статус: спецификация принята PO 23.12.2026 (D-241). Вопрос 2 — да: большие экраны и складные устройства — принятое исключение релиза 1. Вопрос 1 (iPad) решает Tural, он записан как Q-90 в `docs/product/open-questions.md`; до его ответа настройки iPad не меняются, остальное делается · Автор: Sergei · 23.12.2026
База: `chore/acceptance-candidate-9` (`5af669f`). «Сейчас» описывает этот код.
Исполнитель: Yuri, после TECH-121; ревью Ivan; затем Idrak.
Решение: D-241 (PO): в релизе 1 на телефонах только вертикальная ориентация. Free и Pro: одинаково (D-45).

### Context

Все экраны нарисованы и проверены только вертикально, но сейчас приложение поворачивается вместе с телефоном. Горизонтальный вид никто не рисовал и не проверял, поэтому он не должен открываться.

### Scope

- Запрет поворота на телефонах: iOS и Android, с момента запуска.
- Проверка в CI, что запрет не пропал.
- Экраны, тексты, API и код на Dart не меняются.

### Сейчас (проверено по коду)

| Где (от `apps/mobile/`) | Что |
|---|---|
| `ios/Runner/Info.plist` и `Info-Debug.plist` | iPhone: Portrait, LandscapeLeft, LandscapeRight. Ключ `~ipad`: все четыре. `UIRequiresFullScreen` нет |
| `ios/Runner.xcodeproj/project.pbxproj` | `TARGETED_DEVICE_FAMILY = "1,2"` в трёх конфигурациях: сборка для iPhone и iPad |
| `android/app/src/main/AndroidManifest.xml` | `screenOrientation` у `MainActivity` нет |
| `android/app/build.gradle.kts` | target SDK берётся из Flutter; в исходниках 3.38.0 это 36, CI требует не меньше 36 |
| `lib/` | `setPreferredOrientations` и кода, зависящего от ориентации, нет |
| `.github/workflows/mobile-ci.yml` | Шаг «iOS plists» уже требует, чтобы два plist совпадали (кроме ATS и имени). Шаг «Release manifest and app ids» уже читает манифест готового APK |

Горизонтальный вид не нужен ни одному экрану: камеры, видео, графиков и WebView в `lib/` и в зависимостях `pubspec.yaml` нет. Голосовой ввод отключён и поворота не требует.

### Business Rules

1. **iPhone.** `UISupportedInterfaceOrientations` содержит одно значение, `UIInterfaceOrientationPortrait`, в обоих plist.
2. **Android.** У `MainActivity` в основном манифесте `android:screenOrientation="portrait"`. `configChanges` не меняется.
3. **`SystemChrome.setPreferredOrientations` не добавляется.** Он срабатывает только после запуска Dart, поэтому экран запуска успел бы открыться горизонтально. Настройки plist и манифеста система читает до первого кадра Flutter, второго места для того же правила не нужно.
4. **Вверх ногами нельзя.** Поэтому на Android `portrait`, а не `sensorPortrait` или `userPortrait`: те разрешают перевёрнутый вид. iPhone без кнопки «Домой» его не поддерживает вовсе.
5. **Android, экран от 600dp** (планшет, раскрытый складной телефон): запрет не действует, система его игнорирует при target SDK 36 на Android 16 и новее [1]. Приложение там поворачивается и занимает весь экран; это известное ограничение. Свойство `PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY` не добавляется: ориентацию оно не фиксирует, а с target SDK 37 не действует [1][2]. Обычные телефоны и внешний экран складных меньше 600dp, для них запрет работает.
6. **iPad.** Пока Tural не ответил на вопрос 1 (Q-90), ключ `~ipad` и `TARGETED_DEVICE_FAMILY` не трогать. Оставить в `~ipad` только Portrait нельзя: при поддержке нескольких окон загрузка в App Store требует все ориентации [3], а отказ от них через `UIRequiresFullScreen` устарел и с SDK iOS 27 больше не отключает изменение размера [4].

### ⚠️ Open Questions

1. **iPad: оставить в сборке или выпустить приложение только для iPhone?** Рекомендация: только для iPhone (`TARGETED_DEVICE_FAMILY = 1` в трёх конфигурациях, ключ `~ipad` удалить из обоих plist).
   - На iPad приложение всё равно ставится и открывается в телефонном виде. Правила App Store (2.4.1) просят, чтобы приложение для iPhone работало на iPad; требования поворачиваться в правилах нет [5].
   - Полного запрета это не даёт: на iPadOS 27 окно приложения для iPhone можно растянуть, и ориентация тогда игнорируется [6].
   - Решить до первой публикации: по словам разработчиков на форуме Apple, убрать iPad из уже выпущенного приложения нельзя [7]. Ответа самой Apple там нет.
   - Если iPad остаётся, четыре ориентации надо рисовать и проверять отдельной задачей.
2. **Большие экраны и складные телефоны: принять, что там приложение поворачивается?** Рекомендация: да, для релиза 1. Запретить нельзя (правило 5). То же на внутреннем экране iPhone Duo: по ответам инженеров Apple, он не учитывает разрешённые ориентации [8].

### ✅ Acceptance Criteria

«CI» — автоматическая проверка в `mobile-ci.yml`; «руками» — Idrak или Tural на устройстве.

- [ ] AC1 (CI) — Given `Info.plist`, When идёт шаг «iOS plists», Then `UISupportedInterfaceOrientations` равен ровно `[UIInterfaceOrientationPortrait]`; любое другое значение или отсутствие ключа роняет шаг. Совпадение с `Info-Debug.plist` проверяет уже существующее сравнение.
- [ ] AC2 (CI) — Given release APK, When идёт шаг «Release manifest and app ids», Then у `MainActivity` `screenOrientation` = 1 (`portrait`); другое значение или отсутствие роняет шаг. Атрибут другой activity (из плагина) не засчитывается.
- [ ] AC3 (один раз, в отчёте) — Given файлы до правки, When запущены новые проверки, Then обе падают; после правки обе проходят.
- [ ] AC4 (руками) — Given iPhone и телефон на Android, автоповорот включён, When телефон повёрнут влево, вправо и вверх ногами на входе, «Главной», «Календаре», в форме записи с открытой клавиатурой, Then приложение остаётся вертикальным, введённый текст на месте.
- [ ] AC5 (руками) — Given приложение закрыто полностью, телефон лежит горизонтально, When приложение открыто с иконки, Then экран запуска и первый экран вертикальные, без рывка.
- [ ] AC6 (руками) — Given телефон горизонтально, When мастер вернулся из WhatsApp, звонка, «Поделиться» или выбора контакта, Then приложение вертикальное, экран тот же.

Виджет-тест не нужен: он не читает plist и манифест.

### Edge cases

| Случай | Ожидание |
|---|---|
| Автоповорот на телефоне выключен | Вертикально, как и при включённом |
| WhatsApp, звонилка, почта, системный выбор контакта на Android | Чужие экраны, поворачиваются по своим правилам |
| Разделённый экран на Android-телефоне | Размер окна задаёт система, оно может быть шире своей высоты. Не запрещаем и не проверяем |
| Android от 600dp, внутренний экран iPhone Duo | Поворачивается (правило 5, вопрос 2) |
| iPad | До ответа на вопрос 1 как сейчас: поворачивается |

### Files

| Файл | Что |
|---|---|
| `apps/mobile/ios/Runner/Info.plist`, `Info-Debug.plist` | правило 1, одинаково в обоих |
| `apps/mobile/android/app/src/main/AndroidManifest.xml` | правило 2 |
| `.github/workflows/mobile-ci.yml` | AC1, AC2: строки в двух существующих шагах, новых шагов нет |
| `apps/mobile/ios/Runner.xcodeproj/project.pbxproj` | только если на вопрос 1 ответ «только iPhone» |

### Definition of Done

AC1–AC3 выполнены, Mobile CI зелёный; `flutter analyze` без новых замечаний, тесты зелёные; AC4–AC6 в чеклисте Idrak.

### 📎 Dependencies

- После TECH-121: только порядок, общих файлов с ней нет.
- Другие задачи партии 9 этих файлов не меняют.

### 🚫 Out of Scope

- Горизонтальный вид, вид для планшетов и складных телефонов.
- Боковые вырезы в нижней панели: вертикально они не нужны.
- Публичная страница записи: это веб-страница, она поворачивается вместе с браузером.
- Переход на target SDK 37 и SDK iOS 27.

### Источники (прочитаны 23.12.2026)

1. [Android: orientation, aspect ratio, resizability](https://developer.android.com/develop/adaptive-apps/guides/app-orientation-aspect-ratio-resizability)
2. [Android 17: restrictions are ignored](https://developer.android.com/about/versions/17/changes/ff-restrictions-ignored)
3. [Форум Apple, 19215](https://developer.apple.com/forums/thread/19215): текст ошибки загрузки, ответы разработчиков, не Apple
4. [Apple TN3192](https://developer.apple.com/documentation/technotes/tn3192-migrating-your-app-from-the-deprecated-uirequiresfullscreen-key)
5. [App Review Guidelines, 2.4.1](https://developer.apple.com/app-store/review/guidelines/)
6. [WWDC26, 278](https://developer.apple.com/videos/play/wwdc2026/278/)
7. [Форум Apple, 701706](https://developer.apple.com/forums/thread/701706)
8. [Форум Apple, 847644](https://developer.apple.com/forums/thread/847644): сводка ответов; один из них говорит обратное

Допущения, на устройстве не проверены: экран запуска подчиняется plist и манифесту (для iOS это описано в [документации Apple](https://developer.apple.com/library/archive/documentation/General/Reference/InfoPlistKeyReference/Articles/iPhoneOSKeys.html), для Android выведено из того, что он принадлежит `MainActivity`); `aapt2` печатает `portrait` как `1`.
