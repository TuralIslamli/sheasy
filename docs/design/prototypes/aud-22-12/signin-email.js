/* AUD-07 · 4. EmailEntryScreen (A2 / UI-21): live format hint + why «Kodu göndər» is disabled. One variant (change of existing screen). */
(function () {
  "use strict";
  const { ic, appbar, esc } = Proto;
  // [value, hint kind, hint html, button enabled, keyboard]
  const ST = {
    empty: ["", "", "Tam ünvanı yazın, məs.: <b>aynur@gmail.com</b>", false, true],
    noat: ["aynur", "", "«@» işarəsi lazımdır — məs.: aynur<b>@gmail.com</b>", false, true],
    nodomain: ["aynur@", "", "«@»-dan sonra poçt xidmətini yazın — məs.: <b>gmail.com</b>", false, true],
    nodot: ["aynur@gmail", "", "Sonunu tamamlayın — məs.: gmail<b>.com</b>", false, true],
    space: ["aynur @gmail.com", "", "Ünvanda boşluq olmamalıdır", false, true],
    valid: ["aynur@gmail.com", "ok", "Ünvan düzgündür", true, true],
    blurred: ["aynur@gmail", "err", "E-poçt ünvanı tam deyil. Məs.: <b>aynur@gmail.com</b>", false, false],
    sending: ["aynur@gmail.com", "", "", "busy", false],
  };
  function email(st) {
    const [v, kind, hint, on, kbd] = ST[st];
    const icon = kind === "ok" ? "checkCircle" : kind === "err" ? "alert" : "info";
    const inputCls = kind === "err" ? " err" : st === "sending" ? "" : " focus";
    const btn = on === "busy" ? `<button class="btn block loading" aria-busy="true">Kodu göndər</button>`
      : `<button class="btn block" ${on ? 'data-go="sending"' : "disabled"} aria-describedby="hint">Kodu göndər</button>`;
    return `${Proto.statusbar()}<div class="flow${kbd ? " withkbd" : ""}"><div class="content">${appbar("", { right: "" })}<h1 class="t-titleXl">E-poçtunuzu daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px">Təsdiq kodunu bu ünvana göndərəcəyik</p>
      <label class="label t-labelSm" for="em">E-poçt</label>
      <div class="input${inputCls}"><input id="em" class="t-bodyMd" type="email" inputmode="email" autocomplete="email" placeholder="ad@gmail.com" value="${esc(v)}" ${st === "sending" ? "disabled" : ""} aria-invalid="${kind === "err"}" aria-describedby="hint">
        ${v && st !== "sending" ? `<button class="end" style="width:44px;height:44px;margin-right:-12px" aria-label="Təmizlə">${ic("x")}</button>` : ""}</div>
      ${hint ? `<div id="hint" class="hint t-labelSm ${kind}" ${kind === "err" ? 'role="alert"' : 'aria-live="polite"'}>${ic(icon)}<span>${hint}</span></div>` : '<div id="hint" class="hint"></div>'}
      </div>${btn}</div>${kbd ? `<div class="kbd t-labelMd" aria-hidden="true" data-a11y-skip>Klaviatura (email: @ və . düymələri ilə)</div>` : ""}`;
  }
  const COPY = [
    ["E-poçt · ad@gmail.com (placeholder)", "Эл. почта · ad@gmail.com", "Email · ad@gmail.com"],
    ["Tam ünvanı yazın, məs.: aynur@gmail.com", "Введите полный адрес, напр.: aynur@gmail.com", "Enter the full address, e.g. aynur@gmail.com"],
    ["«@» işarəsi lazımdır — məs.: aynur@gmail.com", "Нужен знак «@» — напр.: aynur@gmail.com", "An “@” is needed — e.g. aynur@gmail.com"],
    ["«@»-dan sonra poçt xidmətini yazın — məs.: gmail.com", "После «@» укажите почтовый сервис — напр.: gmail.com", "After “@” type the mail service — e.g. gmail.com"],
    ["Sonunu tamamlayın — məs.: gmail.com", "Допишите окончание — напр.: gmail.com", "Finish the ending — e.g. gmail.com"],
    ["Ünvanda boşluq olmamalıdır", "В адресе не должно быть пробелов", "The address must not contain spaces"],
    ["Ünvan düzgündür", "Адрес верный", "Address looks right"],
    ["E-poçt ünvanı tam deyil. Məs.: aynur@gmail.com", "Адрес почты неполный. Напр.: aynur@gmail.com", "The email address is incomplete. E.g. aynur@gmail.com"],
    ["Təmizlə", "Очистить", "Clear"],
  ];
  const screens = Object.keys(ST).map((k, i) => ({ id: k, name: ["Пусто (фокус)", "Ввод: нет «@»", "Ввод: нет домена", "Ввод: нет точки", "Ввод: пробел", "Верный адрес", "Ушли из поля с неполным адресом", "Отправка"][i],
    render: () => email(k), states: [["default", "—"]], copy: COPY,
    note: i === 0 ? "Подсказка под полем видна всегда и меняется по мере ввода: говорит, чего не хватает, на примере. Пока пользователь печатает — нейтральный цвет (не ругаем на полуслове); красный — только если ушёл из поля с неполным адресом. Кнопка остаётся неактивной, но подсказка прямо над ней объясняет почему (aria-describedby). Пример «ad@nümunə.az» заменён: домен с ü/ə путает и сам может не пройти проверку. Проверка формата — та же, что сейчас (бэкенд не меняется)."
      : "" }));
  Proto.start({ title: "AUD-07 · 4. Вход: подсказка формата e-mail", intro: "Замечание Tural 22.12: пока e-mail введён не полностью, «Kodu göndər» неактивна и непонятно почему. Один вариант (изменение существующего экрана A2). Каждое состояние — отдельный пункт «Экран».", screens, navMap: {} });
})();
