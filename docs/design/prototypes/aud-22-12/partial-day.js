/* AUD-07 · 3. Partial working day on one date (leave earlier / longer break). Decision Tural 22.12: before R1 (lifts Q-57 / D-49 limit).
   Today = 22.12.2026 (çərşənbə axşamı). Example: 24 dekabr, cümə axşamı — normally 10:00–19:00, break 13:00–14:00. Mock data only. */
(function () {
  "use strict";
  const { ic, appbar, sw, sheet, toast, WD, WDF, MGEN } = Proto;
  const NORM = { s: "10:00", e: "19:00", br: [["13:00", "14:00"]] };
  const CUST = { s: "10:00", e: "17:00", br: [["13:00", "15:00"]] };
  const chev = () => ic("right").replace("<svg", '<svg class="chev"');
  const sm = (n) => ic(n).replace("<svg", '<svg style="width:14px;height:14px"');
  const toMin = (t) => { const [h, m] = t.split(":").map(Number); return h * 60 + m; };
  const pct = (t) => ((toMin(t) - 8 * 60) / (12 * 60)) * 100;
  const timeline = (d) => `<div class="timeline" aria-hidden="true"><span class="w" style="left:${pct(d.s)}%;width:${pct(d.e) - pct(d.s)}%"></span>
      ${d.br.map((b) => `<span class="b hatch" style="left:${pct(b[0])}%;width:${pct(b[1]) - pct(b[0])}%"></span>`).join("")}</div>
      <div class="tl-axis t-micro" aria-hidden="true"><span>08</span><span>11</span><span>14</span><span>17</span><span>20</span></div>`;
  const brTxt = (d) => d.br.map((b) => `${b[0]} – ${b[1]}`).join(", ");
  const sumTxt = (d) => `${d.s} – ${d.e} · fasilə ${brTxt(d)}`;

  function timePair(label, s, e, o = {}) {
    const box = (k, v, changed, err) => `<button class="input select${err ? " err" : ""}" style="flex:1" aria-label="${label}, ${k} ${v}"><span class="col"><span class="t-caption muted">${k}</span><span class="t-titleSm">${v}${changed ? ` <span class="t-labelSm was">${changed}</span>` : ""}</span></span></button>`;
    return `<div><span class="label t-labelSm">${label}</span><div class="row" style="gap:8px">${box("Başlama", s, o.ws)}<span class="muted">–</span>${box("Bitmə", e, o.we, o.err)}</div>
      ${o.err ? `<div class="errmsg t-labelSm">${ic("alert")}<span>${o.err}</span></div>` : ""}</div>`;
  }
  function hoursEditor(d, o = {}) {
    const changed = o.changed;
    return `${timePair("İş saatları", d.s, d.e, { we: changed && d.e !== NORM.e ? NORM.e : "", err: o.errHours })}
      <div class="mt5"><span class="label t-labelSm">Fasilələr · ${d.br.length}/3</span>
        ${d.br.map((b, k) => `<div class="row" style="min-height:52px;border-bottom:1px solid var(--border-default)"><span class="plate ${o.errBr ? "danger" : ""}" style="width:32px;height:32px">${ic("coffee")}</span>
          <span class="grow"><span class="t-bodyMd">${b[0]} – ${b[1]}</span>${changed && b[1] !== NORM.br[0][1] ? ` <span class="t-labelSm was">${NORM.br[0][0]} – ${NORM.br[0][1]}</span>` : ""}
          ${o.errBr ? `<span class="t-labelSm error-t" style="display:block">${o.errBr}</span>` : ""}</span><button class="iconbtn" aria-label="Fasiləni sil ${b[0]} – ${b[1]}">${ic("trash")}</button></div>`).join("")}
        <button class="btn ghost" style="padding-left:0">${ic("plus")} Fasilə əlavə et</button></div>
      <div class="mt3">${timeline(d)}</div>
      <p class="t-caption muted mt2">Adi qrafik (cümə axşamı): ${sumTxt(NORM)}</p>`;
  }

  // ---------- İş qrafiki (both variants list exceptions here) ----------
  const EXC = [
    { t: "24 dekabr, cümə axşamı", sub: "Xüsusi saatlar · 10:00 – 17:00", kind: "part" },
    { t: "31 dekabr", sub: "Bütün gün bağlı", kind: "off" },
    { t: "1 – 5 yanvar", sub: "Məzuniyyət · bütün gün bağlı", kind: "off" },
  ];
  function schedule(o = {}) {
    const list = (o.noPart ? EXC.slice(1) : EXC).map((x) => `<button class="li" data-go="${o.editGo || "edit"}" aria-label="${x.t}, ${x.sub}. Redaktə et">
        <span class="plate ${x.kind === "part" ? "warn" : ""}">${ic(x.kind === "part" ? "clock" : "calOff")}</span>
        <span class="grow"><span class="t-labelLg" style="display:block">${x.t}</span><span class="t-caption muted">${x.sub}</span></span>${chev()}</button>`).join("");
    const week = WDF.map((n, i) => `<div class="li" style="min-height:48px"><span class="grow t-labelLg">${n}</span><span class="t-labelLg ${i === 6 ? "muted" : ""}">${i === 6 ? "İstirahət" : i === 5 ? "10:00 – 16:00" : "10:00 – 19:00"}</span></div>`).join("");
    return `${Proto.statusbar()}<div class="scroll no-nav">${appbar("İş qrafiki")}
      <div class="section" style="margin-top:8px"><div class="section-head"><h2 class="t-labelLg">Həftəlik iş saatları</h2></div><div class="card flush">${week}</div>
      <p class="t-caption muted mt2" style="padding:0 4px">Ümumi fasilə: 13:00 – 14:00</p></div>
      <div class="section"><div class="section-head"><h2 class="t-labelLg">${o.title || "Xüsusi günlər"}</h2></div>
        <div class="card flush">${list}</div>
        ${o.addBtn ? `<button class="btn secondary block mt3" data-go="add">${ic("plus")} ${o.addBtn}</button>` : `<p class="t-caption muted mt2" style="padding:0 4px">Bir günün saatlarını dəyişmək üçün Təqvimdə həmin günü açın</p>`}</div></div>${o.toast || ""}`;
  }

  // ---------- A · from İş qrafiki: one editor «Tarix əlavə et» with mode ----------
  function miniMonth(sel) {
    const first = new Date(2026, 11, 1), lead = Proto.wd(first);
    let c = WD.map((w) => `<span class="wd t-micro">${w}</span>`).join("") + "<span></span>".repeat(lead);
    for (let d = 1; d <= 31; d++) { const past = d < 22; c += `<button class="d${past ? " past" : ""}${d === sel ? " sel" : ""}" ${past ? "disabled" : ""} aria-label="${d} dekabr"><span class="t-labelMd">${d}</span></button>`; }
    return `<div class="mini"><div class="row between" style="margin:0 -8px"><button class="iconbtn" aria-label="Əvvəlki ay" disabled>${ic("left")}</button><span class="t-labelLg">Dekabr 2026</span><button class="iconbtn" aria-label="Növbəti ay">${ic("right")}</button></div><div class="mgrid">${c}</div></div>`;
  }
  function editorA(st) {
    const whole = st === "whole";
    const d = st === "add" ? NORM : CUST;
    const err = st === "error";
    const dd = err ? { s: "10:00", e: "12:30", br: [["13:00", "15:00"]] } : d;
    const seg = `<div class="seg" role="radiogroup" aria-label="Növ"><button role="radio" aria-checked="${whole}" class="t-labelLg" data-go="whole"><span>Bütün gün bağlı</span></button><button role="radio" aria-checked="${!whole}" class="t-labelLg" data-go="edited"><span>Xüsusi saatlar</span></button></div>`;
    const body = `${seg}<div class="mt3">${miniMonth(24)}</div>
      <div class="card mt3 raisedctx" style="padding:10px 16px;background:var(--bg-surfaceRaised);border-color:var(--border-strong)"><span class="t-caption muted">Seçilmiş gün</span><div class="t-titleSm">24 dekabr, cümə axşamı</div></div>
      <div class="mt5">${whole ? `<p class="t-bodySm muted">Bu tarixdə online qeyd tam bağlı olacaq. Bir neçə gün üçün «Tarix aralığı» seçin.</p>` : hoursEditor(dd, { changed: st !== "add", errBr: err ? "Fasilə iş saatlarının içində olmalıdır" : "" })}</div>`;
    return schedule({ addBtn: "Tarix əlavə et", noPart: true }) + sheet("Tarix əlavə et", body, `<button class="btn block" ${err ? "disabled" : ""} data-go="${st === "add" ? "edited" : "conflict"}">Saxla</button>`, { full: true });
  }

  // ---------- B · from Təqvim day: «İş saatları» row → day editor (same as weekly DayEditorSheet) ----------
  function calendar(custom, extra = "") {
    const week = [21, 22, 23, 24, 25, 26, 27];
    const strip = `<div class="card" style="padding:16px 12px 8px"><div class="t-labelLg" style="padding:0 4px">Dekabr 2026</div>
      <div class="mgrid mt3">${WD.map((w, i) => `<span class="wd t-micro" style="${i > 4 ? "color:var(--status-error)" : ""}">${w}</span>`).join("")}
      ${week.map((d) => `<button class="d${d === 24 ? " sel" : ""}${d === 24 && custom ? " part" : ""}${d < 22 ? " past" : ""}" aria-label="${d} dekabr${d === 24 && custom ? ", xüsusi saatlar" : ""}"><span class="t-labelMd">${d}</span></button>`).join("")}</div>
      <button class="btn ghost block t-labelSm" style="color:var(--text-secondary)">${ic("down")} Ayı göstər</button></div>`;
    const hours = `<button class="dayhours${custom ? " custom" : ""}" data-go="${custom ? "edited" : "editor"}" aria-label="24 dekabr iş saatları: ${sumTxt(custom ? CUST : NORM)}. Dəyiş">
      <span class="plate ${custom ? "warn" : ""}" style="width:32px;height:32px">${ic("clock")}</span>
      <span class="col grow" style="text-align:left"><span class="t-labelLg">${(custom ? CUST : NORM).s} – ${(custom ? CUST : NORM).e}</span>
      <span class="t-caption muted">${custom ? "Bu gün üçün xüsusi saatlar" : "İş saatları"} · fasilə ${brTxt(custom ? CUST : NORM)}</span></span><span class="t-labelMd accent">Dəyiş</span></button>`;
    const appts = [{ c: "Nigar Abbasova", s: "Manikür", t: "11:00 – 11:45" }, { c: "Murad Əliyev", s: "Pedikür", t: "17:30 – 18:30" }];
    return `${Proto.statusbar()}<div class="scroll"><div style="height:8px"></div>${strip}
      <div class="row between mt5" style="padding:0 4px"><span class="col"><span class="t-labelLg">24 dekabr</span><span class="t-caption muted">Cümə axşamı · 2 qeyd · 75 ₼</span></span><button class="btn sm">${ic("plus")} Qeyd</button></div>
      ${hours}
      ${appts.map((a) => `<div class="card mt3" style="border-left:3px solid var(--text-accent)"><div class="t-titleSm">${a.c}</div><div class="t-bodyMd muted">${a.s}</div>
        <div class="row mt2" style="gap:8px"><span class="pill t-labelSm">${sm("clock")} ${a.t}</span>${custom && a.c === "Murad Əliyev" ? '<span class="pill warn t-labelSm">İş saatlarından kənar</span>' : ""}</div></div>`).join("")}
    </div>${Proto.nav("cal")}${extra}`;
  }
  function editorB(st) {
    const err = st === "error";
    const off = st === "off";
    const d = st === "editor" ? NORM : err ? { s: "10:00", e: "12:30", br: [["13:00", "15:00"]] } : CUST;
    const body = `<p class="row t-bodySm muted" style="gap:6px">${sm("info")}Yalnız bu tarix üçün. Həftəlik qrafik dəyişmir</p>
      <div class="mt4">${sw(!off, "İş günü", off ? "Bu tarix bütün gün bağlı — online qeyd yoxdur" : "", 'aria-label="İş günü" data-go="' + (off ? "edited" : "off") + '"')}</div>
      ${off ? "" : `<div class="mt4">${hoursEditor(d, { changed: st !== "editor", errBr: err ? "Fasilə iş saatlarının içində olmalıdır" : "" })}</div>`}
      ${st !== "editor" ? `<button class="btn ghost mt2" style="padding-left:0" data-go="calendar">${ic("refresh")} Adi qrafikə qaytar</button>` : ""}`;
    return calendar(false) + sheet("24 dekabr, cümə axşamı", body, `<button class="btn block" ${err || st === "editor" ? "disabled" : ""} data-go="conflict">Saxla</button>`);
  }
  const conflictSheet = (back) => sheet("Yeni saatlara düşməyən qeyd", `<p class="t-bodyMd">1 qeyd 24 dekabrın yeni saatlarına düşmür. O ləğv edilməyib — müştəri ilə əlaqə saxlayın</p>
      <div class="row" style="border-bottom:1px solid var(--border-default);padding:12px 0;align-items:flex-start"><span class="grow col" style="gap:2px"><span class="t-labelSm muted">24 dekabr, cümə axşamı</span>
      <span class="t-titleSm">17:30 – 18:30 · Murad Əliyev</span><span class="t-bodySm muted">Pedikür</span><span class="pill warn t-labelSm mt1" style="align-self:flex-start">İş saatlarından kənar</span></span>
      <button class="btn secondary sm" aria-label="Zəng et: Murad Əliyev">${ic("phone")} Zəng et</button></div>`, `<button class="btn secondary block" data-go="${back}">Bağla</button>`);

  const savedToast = toast("Yadda saxlanıldı. Online qeyd yeni saatlarla açıqdır");
  function pageA(st) {
    if (st === "list") return schedule({ addBtn: "Tarix əlavə et", editGo: "edited" });
    if (st === "conflict") return schedule({ addBtn: "Tarix əlavə et" }) + conflictSheet("list");
    return editorA(st);
  }
  function pageB(st) {
    if (st === "calendar") return calendar(false);
    if (st === "custom") return calendar(true, savedToast);
    if (st === "conflict") return calendar(true) + conflictSheet("custom");
    if (st === "schedule") return schedule({ title: "Xüsusi günlər", editGo: "edited" });
    return editorB(st);
  }
  const COPY = [
    ["Xüsusi günlər", "Особые дни", "Special days"],
    ["Tarix əlavə et", "Добавить дату", "Add a date"],
    ["Bütün gün bağlı · Xüsusi saatlar", "Закрыто весь день · Особые часы", "Closed all day · Custom hours"],
    ["Xüsusi saatlar · 10:00 – 17:00", "Особые часы · 10:00 – 17:00", "Custom hours · 10:00 – 17:00"],
    ["Adi qrafik (cümə axşamı): 10:00 – 19:00 · fasilə 13:00 – 14:00", "Обычный график (четверг): 10:00 – 19:00 · перерыв 13:00 – 14:00", "Usual schedule (Thursday): 10:00 – 19:00 · break 13:00 – 14:00"],
    ["Yalnız bu tarix üçün. Həftəlik qrafik dəyişmir", "Только на эту дату. Недельный график не меняется", "This date only. Your weekly schedule stays the same"],
    ["İş saatları · Bu gün üçün xüsusi saatlar · Dəyiş", "Рабочие часы · Особые часы на этот день · Изменить", "Working hours · Custom hours for this day · Change"],
    ["Adi qrafikə qaytar", "Вернуть обычный график", "Back to usual schedule"],
    ["Bu tarix bütün gün bağlı — online qeyd yoxdur", "Эта дата закрыта весь день — онлайн-записи нет", "Closed all day on this date — no online booking"],
    ["Fasilə iş saatlarının içində olmalıdır", "Перерыв должен быть внутри рабочего времени", "The break must be within working hours"],
    ["Yeni saatlara düşməyən qeyd · 1 qeyd 24 dekabrın yeni saatlarına düşmür. O ləğv edilməyib — müştəri ilə əlaqə saxlayın", "Запись вне новых часов · 1 запись не попадает в новые часы 24 декабря. Она не отменена — свяжитесь с клиентом", "Appointment outside new hours · 1 appointment falls outside the new hours on 24 December. It is not cancelled — contact the client"],
    ["Yadda saxlanıldı. Online qeyd yeni saatlarla açıqdır", "Сохранено. Онлайн-запись открыта по новым часам", "Saved. Online booking is open with the new hours"],
    ["Bir günün saatlarını dəyişmək üçün Təqvimdə həmin günü açın", "Чтобы изменить часы одного дня, откройте этот день в Календаре", "To change one day's hours, open that day in Calendar"],
  ];
  const screens = [
    { id: "b", name: "B · Из Календаря (рекомендация)", render: pageB, copy: COPY,
      states: [["calendar", "День в Календаре: строка «İş saatları»"], ["editor", "Редактор дня (открыт, без изменений)"], ["edited", "Изменено: до 17:00, перерыв до 15:00"], ["off", "Выключен «İş günü» → весь день закрыт"], ["error", "Ошибка: перерыв вне часов"], ["conflict", "После «Saxla»: запись вне новых часов"], ["custom", "День с особыми часами + тост"], ["schedule", "İş qrafiki: список «Xüsusi günlər»"]],
      note: "<b>Рекомендация.</b> Вход там, где мастер думает о конкретном дне: Təqvim → день → строка «İş saatları · Dəyiş». Редактор — тот же лист, что для дня недели (DayEditorSheet), с пометкой «Yalnız bu tarix üçün»; старые значения зачёркнуты рядом, таймлайн показывает день. Выключатель «İş günü» закрывает весь день (это и есть выходной на дату). После сохранения — та же проверка конфликтов, что у графика. В İş qrafiki — список «Xüsusi günlər» для обзора. Плюсы: 2 тапа из календаря; переиспользует готовый лист; сразу видно записи этого дня. Минусы: два места (календарь + список в графике); только одна дата за раз." },
    { id: "a", name: "A · Из İş qrafiki", render: pageA, copy: COPY,
      states: [["list", "İş qrafiki: «Xüsusi günlər»"], ["add", "Tarix əlavə et → Xüsusi saatlar (по умолчанию обычные)"], ["edited", "Изменено: до 17:00, перерыв до 15:00"], ["whole", "Режим «Bütün gün bağlı»"], ["error", "Ошибка: перерыв вне часов"], ["conflict", "После «Saxla»: запись вне новых часов"]],
      note: "Расширяем редактор выходных: «İstirahət günləri» → «Xüsusi günlər», в листе выбор «Bütün gün bağlı / Xüsusi saatlar», дата в календаре, часы подставляются из дня недели. Плюсы: все исключения в одном месте и одном листе; меньше изменений в Календаре. Минусы: далеко (Ayarlar → İş qrafiki → Tarix əlavə et), мастер не видит свои записи этого дня при правке; лист длинный (календарь + часы + перерывы)." },
  ];
  Proto.start({ title: "AUD-07 · 3. Неполный рабочий день на дату", intro: "Решение Tural 22.12: делаем до R1. Пример: 24 декабря уйти в 17:00 вместо 19:00 и вернуться с обеда в 15:00 вместо 14:00. Рекомендация: <b>B</b>. Правила (диапазоны, до 3 перерывов, конфликты) — в спеке Sergei.", screens, navMap: {} });
})();
