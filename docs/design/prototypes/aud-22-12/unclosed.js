/* AUD-07 · 2. Home block «Bağlanmamış qeydlər»: past appointments still «Gözlənilir». Today = 22.12.2026. Mock data only. */
(function () {
  "use strict";
  const { ic, money, initials, sheet, field, toast } = Proto;
  const ALL = [
    { c: "Aysel Hüseynova", s: "Pedikür", d: "Bu gün, 10:00", p: 45 },
    { c: "Leyla Məmmədova", s: "Manikür", d: "Dünən, 18:00", p: 30 },
    { c: "Könül Rəhimova", s: "Manikür + gel-lak", d: "Dünən, 15:00", p: 60 },
    { c: "Nərmin Əliyeva", s: "Qaş dizaynı", d: "20 dekabr, 17:00", p: 25 },
    { c: "Fidan Kərimova", s: "Manikür", d: "19 dekabr, 12:00", p: 30 },
  ];
  const undoToast = (t) => toast(t, "checkCircle").replace("</div>", `<button class="undo t-labelMd">Geri al</button></div>`);

  // ---------- A · list block ----------
  function blockA(items, o = {}) {
    const rows = items.slice(0, 3).map((a, i) => `<div class="urow${o.errAt === i ? " err" : ""}">
      <span class="col grow" style="min-width:0"><span class="t-titleSm ellipsis">${a.c}</span><span class="t-bodySm muted ellipsis">${a.s} · ${money(a.p)}</span>
      ${o.errAt === i ? `<span class="t-labelSm error-t row" style="gap:4px">${ic("alert").replace("<svg", '<svg style="width:14px;height:14px"')}Saxlanmadı. Yenidən cəhd edin</span>` : `<span class="t-labelSm muted">${a.d}</span>`}</span>
      <button class="btn sm" data-go="${o.errAt === i ? "default" : "closed"}" aria-label="Tamamlandı: ${a.c}, ${a.s}">${o.errAt === i ? ic("refresh") + " Təkrar" : "Tamamlandı"}</button>
      <button class="iconbtn" data-go="more" aria-label="Digər: ${a.c}">${ic("more")}</button></div>`).join("");
    const more = items.length > 3 ? `<button class="btn ghost block" style="border-top:1px solid var(--border-default);border-radius:0">Hamısını göstər · ${items.length}</button>` : "";
    return `<div class="card ublock"><div class="uh"><span class="plate warn" style="width:36px;height:36px">${ic("clock")}</span>
      <span class="col grow"><span class="t-titleSm">Bağlanmamış qeydlər · ${items.length}</span><span class="t-caption muted">Nəticəni qeyd edin — gəlir yalnız «Tamamlandı»-dan sonra sayılır</span></span></div>${rows}${more}</div>`;
  }
  const actions = (a) => sheet(`${a.c} · ${a.s}`, `<p class="t-bodySm muted">${a.d} · ${money(a.p)}</p><div class="actlist mt2">
      <button class="li" data-go="price">${ic("wallet")}<span class="grow t-labelLg">Qiyməti dəyiş və tamamla</span>${ic("right").replace("<svg", '<svg class="chev"')}</button>
      <button class="li" data-go="noshow">${ic("x")}<span class="grow t-labelLg">Gəlmədi</span></button>
      <button class="li">${ic("file")}<span class="grow t-labelLg">Qeydi aç</span>${ic("right").replace("<svg", '<svg class="chev"')}</button>
      <button class="li danger">${ic("trash")}<span class="grow t-labelLg">Ləğv et</span></button></div>`, "");
  const priceSheet = (a) => sheet("Qiyməti dəyiş", `<p class="t-bodySm muted">${a.c} · ${a.s} · ${a.d}</p>
      ${field({ label: "Yekun qiymət", value: "50", state: "focus", end: "₼", cls: "mt4", help: "Xidmətin qiyməti: 45 ₼. Dəyişiklik yalnız bu qeydə aiddir", attrs: 'inputmode="decimal"' })}`,
      `<button class="btn block" data-go="closed">${ic("check")} Tamamla · 50 ₼</button>`);

  function homeA(st) {
    let items = ALL.slice(0, 3), sum = 0, extra = "", o = {};
    if (st === "many") items = ALL;
    if (st === "closed") { items = ALL.slice(1, 3); sum = 45; extra = undoToast("Aysel H. · Tamamlandı · +45 ₼"); }
    if (st === "noshow") { items = ALL.slice(1, 3); extra = undoToast("Aysel H. · Gəlmədi"); }
    if (st === "error") o.errAt = 0;
    if (st === "done") { items = []; sum = 45; extra = toast("Bütün qeydlər bağlandı"); }
    const block = items.length ? blockA(items, o) : "";
    let h = AudHome({ block, sum, count: 3, toast: extra });
    if (st === "more") h += actions(ALL[0]);
    if (st === "price") h += priceSheet(ALL[0]);
    return h;
  }

  // ---------- B · one card at a time ----------
  function blockB(i, n, a) {
    return `<div class="card ucard"><div class="row between"><span class="row" style="gap:8px"><span class="plate warn" style="width:32px;height:32px">${ic("clock")}</span><span class="t-titleSm">Nəticəni qeyd edin</span></span>
      <span class="row" style="gap:8px"><span class="dots" aria-hidden="true">${Array.from({ length: n }, (_, k) => `<i class="${k === i ? "on" : ""}"></i>`).join("")}</span><span class="t-labelSm muted">${i + 1}/${n}</span></span></div>
      <div class="row mt4" style="align-items:flex-start"><span class="avatar">${initials(a.c)}</span><span class="col grow" style="min-width:0"><span class="t-titleSm ellipsis">${a.c}</span><span class="t-bodyMd muted">${a.s}</span><span class="t-labelSm muted mt1">${a.d}</span></span>
      <button class="t-titleMd" style="min-height:44px;padding:0 4px" data-go="price" aria-label="Qiymət ${money(a.p)}. Dəyiş">${money(a.p)} ${ic("edit").replace("<svg", '<svg style="width:14px;height:14px;color:var(--text-secondary)"')}</button></div>
      <div class="acts"><button class="btn sm" data-go="${i + 1 < n ? "next" : "done"}">${ic("check")} Tamamlandı</button><button class="btn secondary sm" data-go="${i + 1 < n ? "next" : "done"}">Gəlmədi</button><button class="iconbtn raised" style="flex:none" data-go="more" aria-label="Digər">${ic("more")}</button></div></div>`;
  }
  function homeB(st) {
    let i = 0, n = 3, sum = 0, extra = "";
    if (st === "next") { i = 1; sum = 45; extra = undoToast("Aysel H. · Tamamlandı · +45 ₼"); }
    if (st === "last") { i = 2; sum = 45; }
    if (st === "done") { sum = 45; extra = toast("Bütün qeydlər bağlandı"); }
    const block = st === "done" ? "" : blockB(i, n, ALL[i]);
    let h = AudHome({ block, sum, count: 3, toast: extra });
    if (st === "more") h += actions(ALL[0]);
    if (st === "price") h += priceSheet(ALL[0]);
    return h;
  }

  const COPY = [
    ["Bağlanmamış qeydlər · 3", "Незакрытые записи · 3", "Unclosed appointments · 3"],
    ["Nəticəni qeyd edin — gəlir yalnız «Tamamlandı»-dan sonra sayılır", "Отметьте результат — доход считается только после «Завершено»", "Mark the result — income counts only after “Completed”"],
    ["Dünən, 18:00 · Bu gün, 10:00", "Вчера, 18:00 · Сегодня, 10:00", "Yesterday, 18:00 · Today, 10:00"],
    ["Tamamlandı · Gəlmədi · Ləğv et · Qeydi aç", "Завершено · Не пришёл · Отменить · Открыть запись", "Completed · No-show · Cancel · Open appointment"],
    ["Qiyməti dəyiş və tamamla · Yekun qiymət · Tamamla · 50 ₼", "Изменить цену и завершить · Итоговая цена · Завершить · 50 ₼", "Change price and complete · Final price · Complete · 50 ₼"],
    ["Xidmətin qiyməti: 45 ₼. Dəyişiklik yalnız bu qeydə aiddir", "Цена услуги: 30 ₼. Изменение касается только этой записи", "Service price: 45 ₼. Applies to this appointment only"],
    ["Aysel H. · Tamamlandı · +45 ₼ · Geri al", "Айсель Г. · Завершено · +45 ₼ · Отменить", "Aysel H. · Completed · +45 ₼ · Undo"],
    ["Saxlanmadı. Yenidən cəhd edin · Təkrar", "Не сохранилось. Попробуйте снова · Повторить", "Not saved. Try again · Retry"],
    ["Hamısını göstər · 5", "Показать все · 5", "Show all · 5"],
    ["Bütün qeydlər bağlandı", "Все записи закрыты", "All appointments closed"],
    ["Nəticəni qeyd edin · 1/3 (B)", "Отметьте результат · 1/3 (B)", "Mark the result · 1/3 (B)"],
  ];
  const screens = [
    { id: "a", name: "A · Список в блоке (рекомендация)", render: homeA, copy: COPY,
      states: [["default", "3 незакрытые"], ["closed", "После «Tamamlandı» + Geri al"], ["noshow", "После «Gəlmədi»"], ["more", "⋯ Другие действия"], ["price", "Изменить цену и завершить"], ["many", "5 записей → «Hamısını göstər»"], ["error", "Ошибка сохранения"], ["done", "Все закрыты — блок исчез"]],
      note: "<b>Рекомендация.</b> Карточка сверху Главной, пока есть прошедшие записи в статусе «Gözlənilir». До 3 строк, остальные — «Hamısını göstər» (лист со всем списком). «Tamamlandı» — одно нажатие, строка уходит, «Məbləğ» растёт (если запись сегодняшняя; вчерашние идут в доход своего дня), тост с «Geri al» 5 с (без диалога). ⋯ — Gəlmədi, цена + завершить (решение Tural 22.12), открыть, отменить. Плюсы: видно сразу сколько и какие; быстро закрыть 5–10 после загруженного дня. Минусы: блок высокий (≈ 290 px при 3 строках), сдвигает «Bu gün» вниз." },
    { id: "b", name: "B · Одна карточка за раз", render: homeB, copy: COPY,
      states: [["default", "1/3"], ["next", "После «Tamamlandı» → 2/3"], ["last", "3/3"], ["more", "⋯ Другие действия"], ["price", "Тап по цене"], ["done", "Все закрыты — блок исчез"]],
      note: "Одна запись крупно, «Tamamlandı» и «Gəlmədi» — обе на виду, цена правится тапом. После действия — следующая (1/3 → 2/3). Плюсы: фиксированная высота, крупные кнопки, «Gəlmədi» без лишнего шага. Минусы: не видно весь список; 10 записей = 10 экранов-карточек; нельзя пропустить одну и закрыть следующую без лишнего жеста." },
  ];
  Proto.start({ title: "AUD-07 · 2. «Bağlanmamış qeydlər» на Главной", intro: "Решение Tural 22.12: прошедшие незакрытые записи — блок на Главной, закрытие одним нажатием; цену можно поправить при «Tamamlandı». «Məbləğ» считает только «Tamamlandı» (№7). Рекомендация: <b>A</b>.", screens, navMap: {} });
})();
