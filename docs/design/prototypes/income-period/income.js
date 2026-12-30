/* FB-17: income for a period, 3 variants side by side. Mock data only; «today» = 30.12.2026 (Wednesday). */
(function () {
  "use strict";
  const { ic, money, addDays, wd, statusbar, nav, sheet, sk } = Proto;
  const TODAY = new Date(2026, 11, 30), FIRST = new Date(2025, 0, 1), MAX_DAYS = 366, NB = "\u00a0";

  // ---------- texts [AZ, RU, EN]; the first group is new, the second is already in the app ----------
  const T = {
    income: ["Gəlir", "Доход", "Income"],
    tileHint: ["Həftə və ay", "Неделя и месяц", "Week and month"],
    week: ["Bu həftə", "Эта неделя", "This week"],
    month: ["Bu ay", "Этот месяц", "This month"],
    lastWeek: ["Keçən həftə", "Прошлая неделя", "Last week"],
    lastMonth: ["Keçən ay", "Прошлый месяц", "Last month"],
    pick: ["Tarix seçin", "Выбрать даты", "Choose dates"],
    segDay: ["Gün", "День", "Day"], segWeek: ["Həftə", "Неделя", "Week"], segMonth: ["Ay", "Месяц", "Month"], segDates: ["Tarix", "Даты", "Dates"],
    from: ["Başlama", "Начало", "Start"], to: ["Bitmə", "Конец", "End"],
    hintFirst: ["Dövrün ilk gününü seçin", "Выберите первый день периода", "Choose the first day"],
    hintLast: ["Dövrün son gününü seçin", "Выберите последний день периода", "Choose the last day"],
    maxYear: ["Ən çox 1 il seçmək olar", "Можно выбрать не больше 1 года", "You can choose up to 1 year"],
    show: ["Göstər", "Показать", "Show"],
    rule: ["Yalnız «Tamamlandı» qeydlər sayılır", "Считаются только записи «Завершено»", "Only “Completed” appointments count"],
    empty: ["Bu dövrdə tamamlanmış qeyd yoxdur", "За этот период нет завершённых записей", "No completed appointments in this period"],
    emptyHint: ["Qeydi «Tamamlandı» edin — məbləğ burada görünəcək", "Отметьте запись «Завершено» — сумма появится здесь", "Mark an appointment “Completed” and the amount will appear here"],
    prev: ["Əvvəlki dövr", "Предыдущий период", "Previous period"], next: ["Növbəti dövr", "Следующий период", "Next period"],
  };
  const NEW = Object.keys(T);
  Object.assign(T, {
    today: ["Bu gün", "Сегодня", "Today"], count: ["Qeydlər", "Записи", "Appointments"], sum: ["Məbləğ", "Сумма", "Amount"],
    stale: ["Məlumatlar köhnə ola bilər", "Данные могли устареть", "Data may be out of date"], thisMonth: ["Gəlir · bu ay", "Доход · этот месяц", "Income · this month"],
    pending: ["Gözləyən qeydlər", "Ожидающие записи", "Upcoming appointments"], hello: ["Günortanız xeyir,", "Добрый день,", "Good afternoon,"],
    offline: ["İnternet bağlantısı yoxdur", "Нет подключения к интернету", "No internet connection"],
    failed: ["Yüklənmədi", "Не удалось загрузить", "Couldn't load"], retry: ["Yenidən cəhd et", "Повторить", "Retry"],
    close: ["Bağla", "Закрыть", "Close"], back: ["Geri", "Назад", "Back"], loading: ["Yüklənir", "Загрузка", "Loading"],
    prevM: ["Əvvəlki ay", "Предыдущий месяц", "Previous month"], nextM: ["Növbəti ay", "Следующий месяц", "Next month"],
    showMonth: ["Ayı göstər", "Показать месяц", "Show month"], collapse: ["Yığ", "Свернуть", "Collapse"], waiting: ["Gözlənilir", "Ожидается", "Scheduled"], done: ["Tamamlandı", "Завершено", "Completed"],
  });
  const G = { theme: "dark", w: "375", ts: "1", lang: "0", data: "ok" };
  const L = (k) => T[k][+G.lang];
  const MN = [Proto.MONTHS, "Январь,Февраль,Март,Апрель,Май,Июнь,Июль,Август,Сентябрь,Октябрь,Ноябрь,Декабрь".split(","),
    "January,February,March,April,May,June,July,August,September,October,November,December".split(",")];
  const MG = [Proto.MGEN, "января,февраля,марта,апреля,мая,июня,июля,августа,сентября,октября,ноября,декабря".split(","), MN[2]];
  const WDS = [Proto.WD, "Пн,Вт,Ср,Чт,Пт,Сб,Вс".split(","), "Mon,Tue,Wed,Thu,Fri,Sat,Sun".split(",")];
  const plural = (n, one, few, many) => { const a = n % 10, b = n % 100; return a === 1 && b !== 11 ? one : a > 1 && a < 5 && (b < 12 || b > 14) ? few : many; };
  const qeyd = (n) => [`${n} qeyd`, `${n} ${plural(n, "запись", "записи", "записей")}`, `${n} appt.`][+G.lang];
  const gun = (n) => [`${n} gün`, `${n} ${plural(n, "день", "дня", "дней")}`, `${n} day${n === 1 ? "" : "s"}`][+G.lang];
  const monthYear = (d) => `${MN[+G.lang][d.getMonth()]} ${d.getFullYear()}`;
  const dm = (d) => `${d.getDate()}${NB}${MG[+G.lang][d.getMonth()]}`;
  const same = (a, b) => a && b && +a === +b;
  // Rule 9: the year as soon as one of the dates is not in the current year; twice when the years differ. No line starts with the dash.
  const span = (a, b) => {
    const ya = a.getFullYear(), yb = b.getFullYear(), y = ya !== TODAY.getFullYear() || yb !== TODAY.getFullYear(), end = dm(b) + (y ? " " + yb : "");
    if (same(a, b)) return end;
    return `${ya === yb && a.getMonth() === b.getMonth() ? a.getDate() : dm(a) + (ya !== yb ? " " + ya : "")}${NB}– ${end}`;
  };
  console.assert(span(new Date(2026, 11, 28), new Date(2027, 0, 3)).replace(/\u00a0/g, " ") === `28 ${MG[+G.lang][11]} 2026 – 3 ${MG[+G.lang][0]} 2027`, "rule 9");

  // ---------- mock income ----------
  const PRICES = [20, 25, 30, 35, 45, 60, 22.5];
  const dayItems = (d) => {
    if (d > TODAY || d.getDay() === 0 || G.data === "empty") return [];
    if (G.data === "zero") return same(d, TODAY) ? [0] : [];
    if (G.data === "big") return same(d, TODAY) ? [6e7] : [];
    if (same(d, TODAY)) return [30, 55];
    const h = d.getDate() * 7 + d.getMonth() * 13 + d.getFullYear();
    return Array.from({ length: 2 + ((h % 11) % 4) }, (_, i) => PRICES[(h + i * 3) % 7]);
  };
  const total = (a, b) => { let sum = 0, n = 0; for (let d = a; d <= b; d = addDays(d, 1)) { const x = dayItems(d); n += x.length; sum += x.reduce((p, q) => p + q, 0); } return { sum, n }; };
  const days = (a, b) => Math.round((b - a) / 864e5) + 1;
  const P = {
    day: (o) => { const d = addDays(TODAY, o); return [d, d]; },
    week: (o) => { const m = addDays(TODAY, -wd(TODAY) + 7 * o); return [m, addDays(m, 6)]; },
    month: (o) => [new Date(2026, 11 + o, 1), new Date(2026, 12 + o, 0)],
  };
  console.assert(total(...P.week(0)).sum === total(addDays(TODAY, -2), TODAY).sum && days(...P.month(0)) === 31, "period maths");

  // ---------- shared pieces ----------
  const S = {
    a: { view: "home" }, b: { view: "cal", day: TODAY, grid: false, m: P.month(0)[0] }, c: { view: "home", seg: "month", off: 0 },
  };
  for (const k in S) S[k].p = { s: null, e: null, wait: false, m: P.month(0)[0] };
  const act = (name, arg) => `data-act="${name}${arg === undefined ? "" : ":" + arg}"`;
  const errBox = () => `<div class="empty" role="alert"><div class="big err">${CLOUD}</div><div class="t-titleSm">${L("offline")}</div>
    <button class="btn secondary block mt5 t-titleMd" ${act("retry")}>${L("retry")}</button></div>`;
  // StaleNotice of the app: the button goes under the text from 130 %.
  const stale = () => `<div class="stale">${CLOUD}<span class="t-bodySm" role="status">${L("stale")}</span><button class="lnk t-labelLg" ${act("retry")}>${L("retry")}</button></div>`;
  const CLOUD = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m2 2 20 20"/><path d="M5.78 5.78A7 7 0 0 0 9 19h8.5a4.5 4.5 0 0 0 1.31-.19"/><path d="M21.53 16.5A4.5 4.5 0 0 0 17.5 10h-1.79A7 7 0 0 0 10 5.07"/></svg>';
  const skel = (h, w) => `<span role="status" aria-label="${L("loading")}" style="display:block">${sk(h, w)}</span>`;
  const avatar = (t) => `<span class="avatar" aria-hidden="true">${t}</span>`;
  const appts = (done) => [["KR", "Könül Rəhimova", "Manikür", "14:00 – 15:30", 45], ["LM", "Leyla Məmmədova", "Pedikür", "16:00 – 16:45", 30], ["AH", "Aysel Hüseynova", "Manikür", "17:30 – 18:30", 35], ["SQ", "Səbinə Quliyeva", "Manikür", "18:30 – 19:15", 30], ["NƏ", "Nigar Əliyeva", "Pedikür", "19:15 – 20:00", 30]]
    .slice(0, done ? done.length : 3).map((x, i) => (done ? [...x.slice(0, 4), done[i]] : x)).map((x) => `<div class="card appt"><div class="row" style="align-items:flex-start">${avatar(x[0])}<div class="grow"><div class="top"><span class="t-titleSm">${x[1]}</span><span class="t-labelLg nowrap">${money(x[4])}</span></div>
      <div class="t-bodyMd muted">${x[2]}</div><div class="chips mt2" style="gap:6px"><span class="pill t-labelSm">${ic("clock")} ${x[3]}</span><span class="pill ${done ? "ok" : ""} t-labelSm">${L(done ? "done" : "waiting")}</span></div></div></div></div>`).join("");
  const none = () => G.data === "empty";

  const CHEV = '<svg class="chev" viewBox="0 0 24 24" aria-hidden="true"><path d="m9 18 6-6-6-6"/></svg>';
  // The other blocks of Home, only to show the order; their looks are in M1-home-r1.md and M-new-online-bookings.md.
  const blocks = () => `<div class="card nb"><span class="plate sm">${ic("globe")}</span><span class="grow"><b class="t-titleSm">Yeni online qeydlər · 3</b><b class="t-labelSmStrong accent">Ən yaxını: sabah, 14:30</b><span class="t-bodySm muted">Leyla Məmmədova · Manikür</span></span>${CHEV}</div>
      <div class="card share"><div class="row">${ic("share")}<span class="t-labelSm">Müştəriləriniz özləri yazılsın</span></div><p class="t-bodySm mt2">Linki paylaşın — müştərilər boş vaxtı özləri seçəcək.</p><div class="row mt3"><span class="btn sm t-labelLg">Paylaş</span><span class="t-labelLg" style="padding:0 16px">Sonra</span></div></div>`;
  const unclosed = () => `<div class="card flush unc"><div class="row"><span class="plate sm warn">${ic("clock")}</span><span class="grow"><b class="t-titleSm">Bağlanmamış qeydlər · 1</b><span class="t-caption muted">Nəticəni qeyd edin — gəlir yalnız «Tamamlandı»-dan sonra sayılır</span></span></div>
      <div class="row"><span class="grow"><b class="t-titleSm">Aysel Hüseynova</b><span class="t-bodySm muted">Pedikür · 45 ₼</span><span class="t-labelSm muted">Dünən, 18:00</span></span><span class="btn sm t-labelLg">Tamamlandı</span></div></div>`;
  function home(tileLink, extra, full) {
    const t = total(TODAY, TODAY);
    const tile = `<span class="plate ok">${ic("wallet")}</span><span class="t-labelSm muted mt3" data-fit style="display:block">${L("sum")}</span><span class="t-titleLg amt" data-fit>${money(t.sum)}</span>`;
    return statusbar() + `<div class="scroll"><div class="row" style="min-height:64px;margin-top:4px">${avatar("AM")}<span class="col grow"><span class="t-labelSm muted">${L("hello")}</span><span class="t-titleLg">Aynur M.</span></span>
      <span class="iconbtn raised" aria-hidden="true">${ic("sun")}</span></div>
      ${full ? blocks() : ""}${extra && ["stale", "offline"].includes(G.data) ? stale() : ""}${full ? unclosed() : ""}<h2 class="t-labelLg muted sec">${L("today")}</h2>
      <div class="tiles2"><div class="card"><span class="plate">${ic("clipboard")}</span><span class="t-labelSm muted mt3" data-fit style="display:block">${L("count")}</span><span class="t-titleLg amt">${t.n + (none() ? 0 : 3)}</span></div>
      ${tileLink ? `<button class="card" ${act("view", "sheet")} aria-label="${L("sum")}, ${L("today")}: ${money(t.sum)}. ${L("tileHint")}">${tile}<span class="t-labelSmStrong accent mt1" style="display:block">${L("tileHint")}</span><svg class="chev" viewBox="0 0 24 24" aria-hidden="true"><path d="m9 18 6-6-6-6"/></svg></button>` : extra ? `<button class="card" ${act("screen", "day")} aria-label="${L("sum")}: ${money(t.sum)}">${tile}${CHEV}</button>` : `<div class="card">${tile}</div>`}</div>
      ${extra || ""}<h2 class="t-labelLg muted sec">${L("pending")}</h2>${none() ? `<div class="card empty t-titleSm">${["Gözləyən qeyd yoxdur", "Ожидающих записей нет", "No upcoming appointments"][+G.lang]}</div>` : appts()}</div>` + nav("home");
  }

  // Date range picker, as «İstirahət günləri»: first tap = first and last day, second = last day; an earlier day starts over.
  function picker(p) {
    const max = p.wait && addDays(p.s, MAX_DAYS - 1) < TODAY ? addDays(p.s, MAX_DAYS - 1) : TODAY, n = p.m.getMonth(), y = p.m.getFullYear(), lead = wd(p.m), len = new Date(y, n + 1, 0).getDate();
    const cells = Array.from({ length: lead }, () => "<span></span>").concat(Array.from({ length: len }, (_, i) => {
      const d = new Date(y, n, i + 1), off = d > max || d < FIRST, e = p.e, inn = p.s && d >= p.s && d <= e;
      const c = ["d", off && "dis", same(d, TODAY) && "today", inn && "inrange", inn && same(d, p.s) && "rs", inn && same(d, e) && "re"].filter(Boolean).join(" ");
      return `<button class="${c}" ${off ? "disabled" : act("day", +d)} aria-pressed="${!!inn}" aria-label="${dm(d)}${same(d, TODAY) ? ", " + L("today") : ""}"><span class="t-labelLg">${i + 1}</span></button>`;
    }));
    const box = (k, d, cur) => `<div class="${cur ? "cur" : ""}"><div class="t-labelSm muted">${L(k)}</div><div class="t-labelLg">${d ? dm(d) + (d.getFullYear() === 2026 ? "" : " " + d.getFullYear()) : "—"}</div></div>`;
    return `<div class="fromto">${box("from", p.s, !p.wait)}${box("to", p.e, p.wait)}</div>
      <div class="monthbar"><button class="iconbtn" aria-label="${L("prevM")}" ${p.m <= FIRST ? "disabled" : act("pm", -1)}>${ic("left")}</button><span class="t-labelLg" aria-live="polite">${monthYear(p.m)}</span>
      <button class="iconbtn" aria-label="${L("nextM")}" ${p.m >= new Date(max.getFullYear(), max.getMonth(), 1) ? "disabled" : act("pm", 1)}>${ic("right")}</button></div>
      <div class="mgrid">${WDS[+G.lang].map((x) => `<span class="wd">${x}</span>`).join("")}${cells.join("")}</div>
      <div class="line t-bodySm muted" role="status">${L(p.wait ? "hintLast" : "hintFirst")}${max < TODAY ? `<br>${L("maxYear")}` : ""}</div>`;
  }
  // Variants A and B: the sum is under the calendar at once, no button.
  function liveFoot(p) {
    if (!p.s) return "";
    if (G.data === "offline") return `<div class="result" role="alert"><span class="t-labelMd error-t">${L("offline")}</span><button class="lnk t-labelLg" ${act("retry")}>${L("retry")}</button></div>`;
    const t = total(p.s, p.e);
    return `<div class="result" role="status"><span><span class="t-labelLg" style="display:block">${span(p.s, p.e)}</span><span class="t-caption muted">${gun(days(p.s, p.e))} · ${qeyd(t.n)}</span></span>
      <span class="r">${G.data === "loading" ? skel(32, "110px") : `<span class="t-titleXl amt" data-fit>${money(t.sum)}</span>`}</span></div>`;
  }
  const mySheet = (title, body, foot, back) => sheet(title, body, foot, { scrimAttr: act("close") })
    .replace('aria-label="Bağla" data-close', `aria-label="${L("close")}" ${act("close")}`)
    .replace('<div class="sh-head">', `<div class="sh-head">${back ? `<button class="iconbtn" style="margin-left:-12px" aria-label="${L("back")}" ${act("view", back)}>${ic("left")}</button>` : ""}`);

  // ---------- A: sheet from the tile «Məbləğ» ----------
  function A(s) {
    const bg = home(true);
    if (s.view === "home") return bg;
    if (s.view === "picker") return bg + mySheet(L("pick"), picker(s.p), liveFoot(s.p), "sheet");
    const row = ([k, [a, b]]) => {
      const t = total(a, b);
      return `<div class="prow"><span><span class="t-labelLg" style="display:block">${L(k)}</span><span class="t-caption muted">${span(a, b)}</span></span>
        <span class="r">${G.data === "loading" ? skel(36, "88px") : `<span class="t-titleLg amt">${money(t.sum)}</span><span class="t-caption muted">${qeyd(t.n)}</span>`}</span></div>`;
    };
    const rows = [["today", P.day(0)], ["week", P.week(0)], ["month", P.month(0)], ["lastWeek", P.week(-1)], ["lastMonth", P.month(-1)]];
    const pick = `<button class="pick" ${act("open")}>${ic("cal")}<span class="t-labelLg grow">${L("pick")}</span>${ic("right")}</button>`;
    return bg + mySheet(L("income"), G.data === "offline" ? errBox() : `<p class="t-bodySm muted">${none() ? L("emptyHint") : L("rule")}</p>${rows.map(row).join("")}${pick}`);
  }

  // ---------- B: totals in «Təqvim» ----------
  function B(s) {
    const mon = addDays(s.day, -wd(s.day)), wr = [mon, addDays(mon, 6)], m0 = s.grid ? s.m : new Date(s.day.getFullYear(), s.day.getMonth(), 1), mr = [m0, new Date(m0.getFullYear(), m0.getMonth() + 1, 0)];
    const dBtn = (d, cls) => `<button class="${cls} ${wd(d) > 4 ? "we" : ""}" ${act("sel", +d)} aria-pressed="${same(d, s.day)}" aria-label="${dm(d)}"><span class="t-labelLg">${d.getDate()}</span></button>`;
    const wds = WDS[+G.lang].map((x, i) => `<span class="wd ${i > 4 ? "we" : ""}">${x}</span>`).join("");
    const grid = s.grid ? `<div class="monthbar"><button class="iconbtn" aria-label="${L("prevM")}" ${act("bm", -1)}>${ic("left")}</button><span class="t-labelLg">${monthYear(s.m)}</span><button class="iconbtn" aria-label="${L("nextM")}" ${act("bm", 1)}>${ic("right")}</button></div>
      <div class="mgrid cal">${wds}${"<span></span>".repeat(wd(s.m))}${Array.from({ length: mr[1].getDate() }, (_, i) => dBtn(addDays(s.m, i), "d")).join("")}</div>`
      : `<div class="t-labelLg" style="margin-bottom:12px">${monthYear(s.day)}</div><div class="wk">${wds}${Array.from({ length: 7 }, (_, i) => dBtn(addDays(mon, i), "")).join("")}</div>`;
    const cell = (label, r) => { const t = total(...r); return `<div><div class="t-caption muted">${label}</div>${G.data === "loading" ? skel(28, "80px") : `<div class="t-titleLg amt" data-fit>${money(t.sum)}</div>`}<div class="t-caption muted">${G.data === "loading" ? "&nbsp;" : qeyd(t.n)}</div></div>`; };
    const totals = `<div class="card totals"><div class="head"><h2 class="t-labelLg">${L("income")}</h2><button class="lnk t-labelLg" ${act("open")}>${L("pick")} ${ic("right")}</button></div>
      ${G.data === "offline" ? `<div class="result" role="alert"><span class="t-bodyMd error-t">${L("failed")}</span><button class="lnk t-labelLg" ${act("retry")}>${ic("refresh")} ${L("retry")}</button></div>`
        : `<div class="cells">${cell(span(...wr), wr)}${cell(monthYear(m0), mr)}</div>`}</div>`;
    const t = total(s.day, s.day), isT = same(s.day, TODAY);
    const page = statusbar() + `<div class="scroll"><div class="card mt3" style="padding-bottom:0">${grid}<button class="toggle t-labelSm" ${act("grid")}>${ic(s.grid ? "up" : "down")} ${L(s.grid ? "collapse" : "showMonth")}</button></div>${totals}
      <div class="mt4" style="padding:0 4px"><h2 class="t-labelLg">${isT ? L("today") : dm(s.day)}</h2><p class="t-caption muted">${dm(s.day)} · ${qeyd(t.n + (isT && !none() ? 3 : 0))} · ${money(t.sum)}</p></div>
      <div class="mt3">${isT ? (none() ? "" : appts()) : appts(dayItems(s.day))}</div></div>` + nav("cal");
    return s.view === "picker" ? page + mySheet(L("pick"), picker(s.p), liveFoot(s.p)) : page;
  }

  // ---------- C: screen «Gəlir» ----------
  function C(s) {
    if (s.view === "home" || s.view === "full") {
      const m = P.month(0), t = total(...m), off = G.data === "offline", load = G.data === "loading";
      const label = L("thisMonth");
      return home(false, `<button class="card inc" ${act("screen")} aria-label="${label}: ${off ? L("failed") : load ? L("loading") : `${money(t.sum)}, ${qeyd(t.n)}`}"><span class="plate ok">${ic("wallet")}</span>
        <span class="grow"><span class="t-labelSm muted" style="display:block">${label}</span>${load ? skel(28, "110px") : off ? `<span class="t-labelLg error-t">${L("failed")}</span>` : `<span class="t-titleLg amt" data-fit>${money(t.sum)}</span>`}</span>${CHEV}</button>`, s.view === "full");
    }
    const own = s.seg === "dates", r = own ? [s.p.s, s.p.e] : P[s.seg](s.off), t = total(...r);
    const first = own || r[0] <= FIRST; // rule 8
    const name = own ? span(...r) : s.seg === "month" ? monthYear(r[0]) : (s.seg === "day" && !s.off ? L("today") + ", " : "") + span(...r);
    const segs = [["day", "segDay"], ["week", "segWeek"], ["month", "segMonth"], ["dates", "segDates"]];
    const step = own ? `<button class="rangebtn t-labelLg" ${act("open")}>${ic("cal")}<span>${name}</span>${ic("edit")}</button>`
      : `<div class="stepper"><button class="iconbtn" aria-label="${L("prev")}" ${first ? "disabled" : act("step", -1)}>${ic("left")}</button><span class="mid t-labelLg" aria-live="polite">${name}</span><button class="iconbtn" aria-label="${L("next")}" ${s.off ? act("step", 1) : "disabled"}>${ic("right")}</button></div>`;
    const body = G.data === "offline" ? errBox()
      : `${G.data === "stale" ? `<div class="mt3">${stale()}</div>` : ""}<div class="card bigsum" style="padding:var(--space-5)" role="status"><div class="t-labelMd muted">${L("income")}</div>${G.data === "loading" ? skel(36, "170px") + `<div class="mt2">${sk(20, "90px")}</div>`
        : `<div class="t-amountLg amt" data-fit>${money(t.sum)}</div><div class="t-bodyMd muted">${qeyd(t.n)}${own ? ` · ${gun(days(...r))}` : ""}</div>${t.n ? "" : `<div class="t-labelLg mt4">${L("empty")}</div><div class="t-bodySm muted mt1">${L("emptyHint")}</div>`}`}</div>
        <p class="rule t-bodySm">${ic("info")}<span>${L("rule")}</span></p>`;
    const page = statusbar() + `<div class="scroll no-nav"><div class="appbar"><button class="iconbtn" aria-label="${L("back")}" ${act("view", "home")}>${ic("left")}</button><h1 class="t-titleLg">${L("income")}</h1></div>
      <div class="seg" role="radiogroup" aria-label="${L("income")}" data-fitgroup>${segs.map(([k, l]) => `<button role="radio" aria-checked="${s.seg === k}" class="t-labelLg" ${act("seg", k)}><span>${L(l)}</span></button>`).join("")}</div>${step}${body}</div>`;
    return s.view === "picker" ? page + mySheet(L("pick"), picker(s.p), `<button class="btn block t-titleMd" ${act("apply")}>${L("show")}</button>`) : page;
  }

  // ---------- jumps for the demo page ----------
  const ten = () => ({ s: new Date(2026, 11, 21), e: TODAY, wait: false, m: P.month(0)[0] });
  const one = () => ({ s: new Date(2026, 11, 21), e: new Date(2026, 11, 21), wait: true, m: P.month(0)[0] });
  const longP = () => ({ s: new Date(2025, 9, 1), e: new Date(2025, 9, 1), wait: true, m: new Date(2026, 9, 1) });
  const yearEnd = () => ({ s: new Date(2025, 11, 28), e: new Date(2026, 0, 3), wait: false, m: new Date(2025, 11, 1) });
  const V = {
    a: { draw: A, title: "A. Лист с Главной", rec: 0, lead: "Нажать «Məbləğ» на Главной. Снизу выезжает лист: все суммы сразу, переключать нечего.",
      jumps: { home: ["Главная", () => ({ view: "home" })], sheet: ["Суммы", () => ({ view: "sheet" })], dates: ["10 дней", () => ({ view: "picker", p: ten() })], pick: ["Выбор дат", () => ({ view: "picker", p: one() })], long: ["Предел 1 год", () => ({ view: "picker", p: longP() })] },
      steps: ["Месяц: Главная → «Məbləğ». Одно нажатие.", "10 дней: «Məbləğ» → «Tarix seçin» → первый день → последний день. Сумма появляется сама.", "Прошлый месяц и прошлая неделя уже в списке."],
      plus: ["Самый короткий путь ко всем суммам", "Нет нового экрана, Главная почти не меняется"], minus: ["Октябрь в декабре можно посмотреть только через выбор дат", "В релизе 2 лист заменит экран Analytics: вход тот же, вид другой"], cost: "Цена разработки: S–M (оценка)" },
    b: { draw: B, title: "B. Итоги в «Təqvim»", rec: 0, lead: "Под календарём карточка: сумма недели и месяца, которые мастер сейчас смотрит.",
      jumps: { cal: ["Неделя", () => ({ view: "cal", day: TODAY, grid: false })], month: ["Месяц", () => ({ view: "cal", day: TODAY, grid: true, m: P.month(0)[0] })], prev: ["Прошлый месяц", () => ({ view: "cal", grid: true, m: P.month(-1)[0], day: new Date(2026, 10, 27) })], dates: ["10 дней", () => ({ view: "picker", p: ten() })], long: ["Предел 1 год", () => ({ view: "picker", p: longP() })] },
      steps: ["Месяц: вкладка «Təqvim». Одно нажатие.", "10 дней: «Təqvim» → «Tarix seçin» → первый день → последний день.", "Прошлый месяц: «Ayı göstər» → стрелка назад. Сумма меняется вместе с календарём."],
      plus: ["Любой прошлый месяц листается привычными стрелками", "Сумма рядом с записями, из которых она сложилась"], minus: ["Список записей дня уходит ниже примерно на 130 точек", "За деньгами в календарь идут не все: найти труднее", "В релизе 2 доход переедет в Analytics, придётся переучиваться"], cost: "Цена разработки: M (оценка)" },
    c: { draw: C, title: "C. Экран «Gəlir»", rec: 1, lead: "На Главной видна сумма за месяц. Нажатие открывает экран: день, неделя, месяц, свои даты и стрелка назад.",
      jumps: { home: ["Главная", () => ({ view: "home" })], full: ["Главная: все блоки", () => ({ view: "full" })], day: ["День", () => ({ view: "screen", seg: "day", off: 0 })], month: ["Месяц", () => ({ view: "screen", seg: "month", off: 0 })], prev: ["Прошлый месяц", () => ({ view: "screen", seg: "month", off: -1 })], week: ["Неделя", () => ({ view: "screen", seg: "week", off: 0 })], first: ["Нижний предел", () => ({ view: "screen", seg: "month", off: -23 })], pick: ["Выбор дат", () => ({ view: "picker", seg: "month", off: 0, p: one() })], dates: ["10 дней", () => ({ view: "screen", seg: "dates", off: 0, p: ten(), own: ten() })], years: ["Два года", () => ({ view: "screen", seg: "dates", off: 0, p: yearEnd(), own: yearEnd() })], long: ["Предел 1 год", () => ({ view: "picker", seg: "month", off: 0, p: longP() })] },
      steps: ["Месяц: виден сразу на Главной, без нажатий.", "10 дней: карточка «Gəlir» → «Tarix» → первый день → последний день → «Göstər».", "Один день: одно нажатие в сетке → «Göstər».", "Прошлый месяц: карточка «Gəlir» → стрелка назад.", "Сегодня: нажать «Məbləğ»."],
      plus: ["Месяц виден без нажатий", "Любой прошлый день, неделя и месяц", "Это верх экрана Analytics, который вы выбрали: в релизе 2 под суммой появятся график и топ услуг"], minus: ["Новый экран и ещё одна карточка на Главной", "Пока без графика экран полупустой"], cost: "Цена разработки: M (оценка)" },
  };

  // ---------- render ----------
  const q = new URLSearchParams(location.search), solo = q.get("solo");
  for (const k in G) if (q.get(k)) G[k] = q.get(k);
  // Text size: the token classes get a multiplier (as the system text size).
  for (const r of document.styleSheets[0].cssRules) if (/^\.t-/.test(r.selectorText || "") && r.selectorText !== ".t-navLabel")
    for (const p of ["fontSize", "lineHeight"]) r.style[p] = `calc(${r.style[p]} * var(--ts))`;
  function fit(root) {
    root.querySelectorAll("[data-fit]").forEach((e) => { let f = parseFloat(getComputedStyle(e).fontSize); while (e.scrollWidth > e.clientWidth && f > 12) (e.style.fontSize = --f + "px"), (e.style.lineHeight = 1.25); });
    // As SegmentLabel in the app (D-302): all labels of a switch keep one size, the largest that fits.
    root.querySelectorAll("[data-fitgroup]").forEach((g) => { const b = [...g.children]; let f = parseFloat(getComputedStyle(b[0]).fontSize); while (b.some((e) => e.firstElementChild.offsetWidth > e.clientWidth - 14) && f > 10) { f--; b.forEach((e) => (e.style.fontSize = f + "px")); } });
  }
  function draw(k) {
    const el = document.querySelector(`[data-phone="${k}"]`), was = el.contains(document.activeElement) && document.activeElement.dataset.act, y = [".scroll", ".sh-body"].map((c) => el.querySelector(c)?.scrollTop || 0);
    el.dataset.theme = G.theme; el.dataset.w = G.w; el.style.setProperty("--ts", G.ts); el.classList.toggle("big", +G.ts > 1.3); el.lang = ["az", "ru", "en"][+G.lang];
    el.innerHTML = V[k].draw(S[k]) + '<div class="homebar" aria-hidden="true"></div>';
    const sh = el.querySelector(".sheet"); if (sh) [...el.children].forEach((c) => { if (c !== sh) c.inert = !c.classList.contains("scrim"); });
    [".scroll", ".sh-body"].forEach((c, i) => { const e = el.querySelector(c); if (e) e.scrollTop = y[i]; });
    fit(el);
    if (was) (el.querySelector(`[data-act="${was}"]`) || el.querySelector(".sheet button, button"))?.focus({ preventScroll: true });
  }
  const ACT = {
    view: (s, v) => { s.view = v; }, // Rule 12: the last own period of this visit, otherwise the period on the screen up to today.
    open: (s) => {
      if (s.own) s.p = { ...s.own }; else if (s.seg !== "dates") { const [a, b] = s.seg ? P[s.seg](s.off) : P.day(0); s.p = { s: a, e: b > TODAY ? TODAY : b }; }
      Object.assign(s.p, { wait: false, m: new Date(s.p.s.getFullYear(), s.p.s.getMonth(), 1) }); s.view = "picker";
    }, screen: (s, v) => Object.assign(s, { view: "screen", seg: v || "month", off: 0, own: null }),
    close: (s, _, k) => { if (s.own) s.p = { ...s.own }; s.view = { a: "home", b: "cal", c: "screen" }[k]; }, apply: (s) => { s.own = { ...s.p }; s.seg = "dates"; s.view = "screen"; },
    seg: (s, v) => { if (v === "dates") ACT.open(s); else { s.seg = v; s.off = 0; } }, step: (s, v) => { s.off += +v; },
    pm: (s, v) => { s.p.m = new Date(s.p.m.getFullYear(), s.p.m.getMonth() + +v, 1); }, bm: (s, v) => { s.m = new Date(s.m.getFullYear(), s.m.getMonth() + +v, 1); },
    grid: (s) => { s.grid = !s.grid; s.m = new Date(s.day.getFullYear(), s.day.getMonth(), 1); }, sel: (s, v) => { s.day = new Date(+v); },
    day: (s, v) => { const d = new Date(+v), p = s.p; if (p.wait && d >= p.s) { p.e = d; p.wait = false; } else { p.s = p.e = d; p.wait = true; } },
    retry: () => { G.data = "ok"; bar(); Object.keys(V).forEach((k) => document.querySelector(`[data-phone="${k}"]`) && draw(k)); },
  };
  const OPTS = [["theme", "Тема", [["dark", "Тёмная"], ["light", "Светлая"]]], ["data", "Состояние", [["ok", "Обычное"], ["loading", "Загрузка"], ["empty", "Нет «Tamamlandı»"], ["zero", "Запись за 0 ₼"], ["big", "60 000 000 ₼"], ["stale", "Старые данные"], ["offline", "Нет сети"]]],
    ["w", "Ширина", [["375", "375"], ["320", "320"], ["430", "430"]]], ["ts", "Текст", [["1", "100 %"], ["1.3", "130 %"], ["2", "200 %"]]], ["lang", "Язык", [["0", "AZ"], ["1", "RU"], ["2", "EN"]]]];
  function bar() {
    const b = document.querySelector(".bar"); if (!b) return;
    b.innerHTML = OPTS.map(([k, l, o]) => `<div class="opt" role="group" aria-label="${l}"><b>${l}</b>${o.map(([v, t]) => `<button data-opt="${k}:${v}" aria-pressed="${G[k] === v}">${t}</button>`).join("")}</div>`).join("");
    document.querySelectorAll(".variant").forEach((e) => e.classList.toggle("wide", G.w === "430"));
  }
  const ul = (x, t = "ul") => `<${t}>${x.map((i) => `<li>${i}</li>`).join("")}</${t}>`;
  const phone = (k) => `<div class="phone" data-phone="${k}" ${solo ? 'id="phone"' : ""}></div>`;
  if (solo) {
    document.body.className = "solo"; document.body.innerHTML = phone(solo);
    Object.assign(S[solo], V[solo].jumps[q.get("view") || Object.keys(V[solo].jumps)[0]][1]());
    draw(solo);
  } else {
    document.body.innerHTML = `<main class="page"><h1>Доход мастера за период: выбран вариант C</h1>
      <p>Телефоны живые: нажимайте прямо в них или на кнопки над ними. Вариант C доведён до спецификации <code>specs/screens/M-income.md</code>; A и B остались для истории. Считаются только записи «Tamamlandı». Имена и суммы придуманы для примера, «сегодня» — 30 декабря 2026.</p>
      <div class="bar"></div><div class="variants">${Object.entries(V).map(([k, v]) => `<section class="variant"><h2>${v.title}${v.rec ? '<span class="rec">выбран 30.12.2026 (D-384)</span>' : ""}</h2><p class="lead">${v.lead}</p>
        <div class="jump">${Object.entries(v.jumps).map(([j, x]) => `<button data-jump="${k}:${j}">${x[0]}</button>`).join("")}</div>${phone(k)}
        <h3>Что делает мастер</h3>${ul(v.steps, "ol")}<h3>Плюсы</h3>${ul(v.plus)}<h3>Минусы</h3>${ul(v.minus)}<p style="margin-top:10px"><b>${v.cost}</b></p></section>`).join("")}</div>
      <h2 style="margin-top:40px;font-size:18px">Новые тексты</h2><table class="copytable"><thead><tr><th>AZ</th><th>RU</th><th>EN</th></tr></thead><tbody>${NEW.map((k) => `<tr>${T[k].map((x) => `<td>${x}</td>`).join("")}</tr>`).join("")}</tbody></table></main>`;
    bar(); Object.keys(V).forEach(draw);
  }
  document.addEventListener("click", (e) => {
    const b = e.target.closest("[data-act],[data-opt],[data-jump],[data-nav]"); if (!b) return;
    if (b.dataset.nav) return e.preventDefault();
    if (b.dataset.opt) { const [k, v] = b.dataset.opt.split(":"); G[k] = v; bar(); document.querySelector(`[data-opt="${k}:${v}"]`).focus(); return Object.keys(V).forEach(draw); }
    if (b.dataset.jump) { const [k, j] = b.dataset.jump.split(":"); Object.assign(S[k], V[k].jumps[j][1]()); return draw(k); }
    const k = b.closest("[data-phone]").dataset.phone, [n, v] = b.dataset.act.split(":");
    ACT[n](S[k], v, k); draw(k);
  });
  document.addEventListener("keydown", (e) => { const p = e.key === "Escape" && e.target.closest && e.target.closest("[data-phone]"); if (p && p.querySelector(".sheet")) { ACT.close(S[p.dataset.phone], 0, p.dataset.phone); draw(p.dataset.phone); } });
})();
