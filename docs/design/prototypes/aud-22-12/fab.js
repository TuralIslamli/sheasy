/* AUD-07 · 1. SHEASY centre button (SheasyFab): 3 variants vs current, light + dark. */
(function () {
  "use strict";
  const { ic } = Proto;
  const V = [
    ["v-cur", "İndiki", "Сейчас: градиент + кольцо 3 px цвета фона + синее свечение 55 % (blur 28). Свечение размывает кольцо."],
    ["v-a", "A · Təmiz", "Тот же градиент бренда и кольцо 3 px, свечения нет; мягкая нейтральная тень (серая, не синяя)."],
    ["v-b", "B · Düz", "Сплошной синий accent.fill, без кольца и тени; кнопка внутри панели, не выступает над ней."],
    ["v-c", "C · Kontur", "Белый (в тёмной — цвет панели) круг с тонкой серой обводкой, синий «+», мягкая нейтральная тень."],
  ];
  const navWith = (cls, pressed) => Proto.nav("home").replace('class="fab"', `class="fab ${cls}${pressed ? " pressed" : ""}"`);
  function board() {
    const zoom = `<div class="zoom" aria-hidden="true">${V.map(([c, n]) => `<figure><div class="z"><span class="fab ${c}" style="position:absolute;left:50%;transform:translateX(-50%)">${ic("plus")}</span></div><figcaption class="t-labelSm muted">${n}</figcaption></figure>`).join("")}</div>`;
    return `${Proto.statusbar()}<div class="scroll no-nav" style="padding-bottom:40px"><h1 class="t-titleLg mt2">SHEASY düyməsi</h1><p class="t-bodySm muted mt1">Yaxından (fon — panelin rəngi)</p>${zoom}
      ${V.map(([c, n]) => `<div class="t-labelLg">${n}</div><div class="navbox">${navWith(c)}</div>`).join("")}</div>`;
  }
  const screens = [{ id: "board", name: "Сравнение всех", render: board, states: [["default", "Все варианты"]],
    note: "Верх — крупно все 4 кнопки на фоне панели. Ниже — каждая на настоящей нижней навигации. Переключите тему: в светлой синее свечение особенно заметно на белом кольце. Pro (янтарный градиент, микрофон): то же правило, янтарное свечение убираем." }]
    .concat(V.map(([c, n, d]) => ({ id: c.replace("v-", ""), name: n, render: (st) => AudHome({ fab: c, pressed: st === "pressed", sum: 60 }),
      states: [["default", "Покой"], ["pressed", "Нажатие"]], note: d })));
  screens[1].note += " Источник: core/navigation/sheasy_fab.dart, shadow.fab в tokens.json.";
  screens[2].note += " <b>Рекомендация.</b> Меняется только тень (shadow.fab → новый shadow.fabNeutral). Кнопка остаётся главным акцентом, кольцо чистое белое / чёрное. Плюсы: минимальная правка (1 токен + 1 файл), узнаваемость сохраняется. Минусы: почти не отличается от текущего на тёмной теме — отличие в чистоте края.";
  screens[3].note += " Плюсы: самый спокойный, как Material 3 (FAB в панели), нет теней — дешевле для слабых Android. Минусы: кнопка теряет «подъём» и выделенность; меняется раскладка панели (кнопка ниже на 24 px). Цвет — accent.fill, не градиент: градиент оставляем логотипу.";
  screens[4].note += " Плюсы: максимально нейтрально, ничего не «светится». Минусы: главная кнопка приложения выглядит как второстепенная; синий «+» на белом слабее как призыв к действию; Pro-вариант (янтарный) в такой форме теряется.";
  Proto.start({ title: "AUD-07 · 1. Кнопка SHEASY в нижнем меню", intro: "Замечание Tural на приёмке 22.12: кнопка «светится», синеватый ореол по краям портит белый / чёрный бордер. 3 варианта + текущий для сравнения. Рекомендация: <b>A · Təmiz</b>.", screens,
    navMap: {} });
})();
