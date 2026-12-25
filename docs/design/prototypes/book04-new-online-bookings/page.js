/* BOOK-04: variants of «Yeni online qeydlər» on Home and of the mark in «Təqvim». Mock data, «today» = Friday 25.12.2026, 10:00. */
(function () {
  "use strict";
  const { esc, initials, MGEN } = Proto;
  const X = {
    calCheck: '<path d="M8 2v4"/><path d="M16 2v4"/><rect width="18" height="18" x="3" y="4" rx="2"/><path d="M3 10h18"/><path d="m9 16 2 2 4-4"/>',
    share2: '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" x2="15.42" y1="13.51" y2="17.49"/><line x1="15.41" x2="8.59" y1="6.51" y2="10.49"/>',
  };
  const ic = (n) => (X[n] ? `<svg viewBox="0 0 24 24" aria-hidden="true">${X[n]}</svg>` : Proto.ic(n));
  const chev = () => ic("right").replace("<svg", '<svg class="chev"');

  // ---------- texts: new keys first, the rest is intl_*.arb of the build ----------
  const L = {
    az: { one: "Yeni online qeyd", many: "Yeni online qeydlər", next: "Ən yaxını", neu: "Yeni", newA11y: (n) => `${n} yeni online qeyd`,
      all: "Hamısı", today: "Bu gün", tom: "Sabah", hi: "Sabahınız xeyir,", cnt: "Qeydlər", sum: "Məbləğ", pend: "Gözləyən qeydlər", sched: "Gözlənilir", done: "Tamamlandı", online: "Online",
      un: "Bağlanmamış qeydlər", unHint: "Nəticəni qeyd edin — gəlir yalnız «Tamamlandı»-dan sonra sayılır", yest: "Dünən",
      bT: "Müştərilər online yazıla bilmir", bB: "Online qeyd səhifəniz tam hazır deyil. Çatışmayanları tamamlayın — müştərilər linklə yazıla biləcək.", bC: "Səbəbinə bax", later: "Sonra",
      nav: ["Əsas", "Təqvim", "Müştərilər", "Ayarlar"], back: "Geri", close: "Bağla", call: "Zəng et", msg: "Mesaj", more: "Digər", theme: "Mövzunu dəyiş",
      month: "Ayı göstər", fold: "Yığ", hours: "İş saatları", change: "Dəyiş", off: "İstirahət günləri", spec: "Xüsusi saatlar", q: (n) => `${n} qeyd`,
      rows: ["Xidmət", "Tarix", "Vaxt", "Müddət", "Qiymət"], hint: "«Tamamlandı» və «Gəlmədi» düymələri qeydin vaxtı çatanda burada görünəcək", edit: "Redaktə et", cancel: "Ləğv et",
      wd: "Be,Ça,Çə,Ca,Cü,Şə,Ba".split(","), mon: MGEN, dur: Proto.dur, monT: ["Dekabr", "Yanvar"] },
    ru: { one: "Новая онлайн-запись", many: "Новые онлайн-записи", next: "Ближайшая", neu: "Новая", newA11y: (n) => `${n === 1 ? "1 новая онлайн-запись" : "новых онлайн-записей: " + n}`,
      all: "Все", today: "Сегодня", tom: "Завтра", hi: "Доброе утро,", cnt: "Записи", sum: "Сумма", pend: "Ожидающие записи", sched: "Ожидается", done: "Завершено", online: "Онлайн",
      un: "Незакрытые записи", unHint: "Отметьте результат — доход считается только после «Завершено»", yest: "Вчера",
      bT: "Клиенты не могут записаться онлайн", bB: "Страница записи не до конца готова. Завершите настройку — и клиенты смогут записываться по ссылке.", bC: "Узнать причину", later: "Позже",
      nav: ["Главная", "Календарь", "Клиенты", "Настройки"], back: "Назад", close: "Закрыть", call: "Позвонить", msg: "Написать", more: "Другое", theme: "Сменить тему",
      month: "Показать месяц", fold: "Свернуть", hours: "Рабочие часы", change: "Изменить", off: "Выходные дни", spec: "Особые часы", q: (n) => `${n} ${n % 10 === 1 && n % 100 !== 11 ? "запись" : n % 10 > 1 && n % 10 < 5 && (n % 100 < 10 || n % 100 > 20) ? "записи" : "записей"}`,
      rows: ["Услуга", "Дата", "Время", "Длительность", "Цена"], hint: "Кнопки «Завершено» и «Не пришёл» появятся здесь, когда наступит время записи", edit: "Редактировать", cancel: "Отменить",
      wd: "Пн,Вт,Ср,Чт,Пт,Сб,Вс".split(","), mon: "января,февраля,марта,апреля,мая,июня,июля,августа,сентября,октября,ноября,декабря".split(","), dur: (m) => { const h = Math.floor(m / 60), r = m % 60; return [h ? h + " ч" : "", r ? r + " мин" : ""].filter(Boolean).join(" "); }, monT: ["Декабрь", "Январь"] },
    en: { one: "New online booking", many: "New online bookings", next: "Next", neu: "New", newA11y: (n) => `${n} new online booking${n > 1 ? "s" : ""}`,
      all: "All", today: "Today", tom: "Tomorrow", hi: "Good morning,", cnt: "Appointments", sum: "Amount", pend: "Upcoming appointments", sched: "Scheduled", done: "Completed", online: "Online",
      un: "Unclosed appointments", unHint: "Mark the result — income counts only after “Completed”", yest: "Yesterday",
      bT: "Clients can't book online", bB: "Your booking page isn't fully set up. Finish it and clients will be able to book via the link.", bC: "See why", later: "Later",
      nav: ["Home", "Calendar", "Clients", "Settings"], back: "Back", close: "Close", call: "Call", msg: "Message", more: "More", theme: "Switch theme",
      month: "Show month", fold: "Collapse", hours: "Working hours", change: "Change", off: "Days off", spec: "Custom hours", q: (n) => `${n} appt.`,
      rows: ["Service", "Date", "Time", "Duration", "Price"], hint: "The “Completed” and “No-show” buttons will appear here at the start time", edit: "Edit", cancel: "Cancel",
      wd: "Mon,Tue,Wed,Thu,Fri,Sat,Sun".split(","), mon: "January,February,March,April,May,June,July,August,September,October,November,December".split(","), dur: (m) => { const h = Math.floor(m / 60), r = m % 60; return [h ? h + " h" : "", r ? r + " min" : ""].filter(Boolean).join(" "); }, monT: ["December", "January"] },
  };

  // ---------- data: [day offset, start, client, service, minutes, price] ----------
  const mk = (id, a, neu) => ({ id, off: a[0], t: a[1], c: a[2], s: a[3], m: a[4], p: a[5], neu });
  const N1 = [1, "14:30", "Leyla Məmmədova", "Manikür", 45, 30], N2 = [2, "12:00", "Aysel Quliyeva", "Gel-lak örtük", 60, 40], N3 = [14, "16:00", "Könül Rəhimova", "Manikür + gel-lak", 90, 60];
  const MANY = [[0, "17:30", "Nərgiz Əliyeva", "Manikür", 45, 30], N1, [1, "16:00", "Lalə Həsənova", "Pedikür", 60, 45], N2, [3, "10:00", "Fidan Kərimli", "Manikür", 45, 30], [4, "11:00", "Zəhra Babayeva", "Gel-lak örtük", 60, 40],
    [5, "15:00", "Ülviyyə Səfərova", "Pedikür", 60, 45], [7, "13:00", "Gülnar İsmayılova", "Manikür", 45, 30], [8, "18:00", "Arzu Nəbiyeva", "Manikür + gel-lak", 90, 60], [11, "09:30", "Rəna Cəfərova", "Manikür", 45, 30], N3, [21, "12:30", "Tünzalə Orucova", "Pedikür", 60, 45]];
  const LONG = [4, "11:00", "Şəhrəbanu Məmmədquluzadə-Rüstəmbəyli", "Kombinə edilmiş manikür, gel-lak örtüyü və dırnaqların bərpası", 150, 120];
  const STATES = {
    "3": { n: [N1, N2, N3], l: "3 записи" }, "1": { n: [N1], l: "1 запись" }, "12": { n: MANY, l: "12 записей" },
    td: { n: [MANY[0], N3], l: "Сегодня и через 2 недели" }, long: { n: [LONG, N3], l: "Длинные имена" },
    un: { n: [N1, N2, N3], un: 1, l: "Вместе с «Bağlanmamış»" }, block: { n: [N1], block: 1, l: "Вместе с «yazıla bilmir»" }, "0": { n: [], l: "Новых нет" },
  };
  const OLD = [[0, "11:00", "Səbinə Quliyeva", "Manikür", 45, 30], [0, "14:00", "Günay Rzayeva", "Pedikür", 60, 45], [1, "11:00", "Nigar Abbasova", "Manikür", 45, 30], [-1, "12:00", "Sevda Qasımova", "Pedikür", 60, 45], [-3, "15:00", "Mina Əsgərova", "Manikür", 45, 30]].map((a, i) => mk("o" + i, a, false));
  const UNCL = [["Aysel Hüseynova", "Pedikür", 45, 0, "09:00"], ["Leyla Məmmədova", "Manikür", 30, 1, "18:00"], ["Könül Rəhimova", "Manikür + gel-lak", 60, 1, "15:00"]];
  const TODAY = new Date(2026, 11, 25);
  const day = (o) => Proto.addDays(TODAY, o);
  const end = (a) => { const [h, m] = a.t.split(":").map(Number), e = h * 60 + m + a.m; return `${String(Math.floor(e / 60)).padStart(2, "0")}:${String(e % 60).padStart(2, "0")}`; };
  const PHONES = { 320: [568, 20, 0], 375: [667, 20, 0], 393: [852, 59, 34], 430: [932, 59, 34] };

  // ---------- one phone; o = { v: A|B|C, k: 1|2, screen, st, theme, lang, w, ts, seen, open, month, sel } ----------
  function phone(o) {
    const t = L[o.lang], S = STATES[o.st], [h, it, ib] = PHONES[o.w], big = o.ts > 1.2;
    const fresh = S.n.map((a, i) => mk("n" + i, a, !o.seen.has("n" + i)));
    const news = fresh.filter((a) => a.neu); // nearest start first
    const every = [...OLD, ...fresh].sort((a, b) => a.t.localeCompare(b.t));
    const dm = (off) => `${day(off).getDate()} ${t.mon[day(off).getMonth()]}`;
    const wd = (off) => t.wd[(day(off).getDay() + 6) % 7];
    const dayName = (off) => (off === 0 ? t.today : off === 1 ? t.tom : dm(off));
    const when = (a) => (a.off < 2 ? `${dayName(a.off)}, ${a.t}` : `${dm(a.off)}, ${wd(a.off)},\u00A0${a.t}`);
    const low = (s) => (/^\d/.test(s) ? s : s[0].toLocaleLowerCase(o.lang) + s.slice(1));
    const line = big ? "" : "ellipsis";
    const lineX = big ? "two" : "ellipsis";
    const title = news.length === 1 ? t.one : `${t.many}\u00A0·\u00A0${news.length}`;

    // ----- existing parts -----
    const nav = (cur) => `<nav class="nav">${[["house", "home"], ["cal", "cal"], null, ["users", ""], ["cog", ""]].map((x, i) => {
      if (!x) return `<span class="gap"></span>`; const j = i > 2 ? i - 1 : i;
      return `<button class="item${x[1] === cur ? " active" : ""}" style="display:flex" ${x[1] ? `data-screen="${x[1]}"` : ""} aria-label="${t.nav[j]}">${ic(x[0])}<span class="t-navLabel" style="${x[1] === cur ? "" : "visibility:hidden"}">${t.nav[j]}</span></button>`; }).join("")}
      <span class="plus" aria-hidden="true">${ic("plus")}</span></nav>`;
    const newPill = `<span class="pill new t-micro">${ic("globe")}${t.neu}</span>`, onlinePill = `<span class="pill t-micro">${ic("globe")}${t.online}</span>`;
    const pills = (a) => (a.id[0] === "o" ? "" : !a.neu ? onlinePill : o.k === 2 ? `<span class="pill new t-micro">${t.neu}</span>${onlinePill}` : newPill);
    const apptCard = (a, withDay) => `<div class="ac"><button class="open" data-open="${a.id}" aria-label="${esc(`${a.neu && a.id[0] === "n" ? t.one + ": " : ""}${a.c}, ${a.s}, ${low(when(a))}, ${t.sched}`)}"></button><div class="in"><span class="av t-labelLg">${initials(a.c)}</span><div class="grow">
      <div style="display:flex;gap:8px"><span class="grow ellipsis t-titleSm">${esc(a.c)}</span><span class="t-labelLg" style="white-space:nowrap">${Proto.money(a.p)}</span></div><div class="t-bodyMd muted ${withDay ? "two" : ""}" style="margin-top:2px">${esc(a.s)}</div>
      <div class="bl"><div class="bs"><span class="pill t-micro">${ic("clock")}${withDay ? dayName(a.off) + ", " : ""}${a.t} – ${end(a)}</span><span class="pill neutral t-micro" style="font-weight:400">${t.dur(a.m)}</span><span class="pill t-micro">${t.sched}</span>${pills(a)}</div>
      <span class="qa"><button class="iconbtn" aria-label="${t.call}: ${esc(a.c)}">${ic("phone")}</button><button class="iconbtn" aria-label="${t.msg}: ${esc(a.c)}">${ic("message")}</button></span></div></div></div></div>`;
    const unclosed = () => `<div class="lc"><div class="head"><span class="plate warn p36">${ic("clock")}</span><div class="grow"><div class="t-titleSm">${t.un} · 3</div><div class="t-caption muted">${t.unHint}</div></div></div>
      ${UNCL.map((u) => `<div class="un"><div class="grow"><div class="t-titleSm">${u[0]}</div><div class="t-bodySm muted">${u[1]} · ${Proto.money(u[2])}</div><div class="t-labelSm muted">${u[3] ? t.yest : t.today}, ${u[4]}</div></div><button class="cta t-labelLg">${t.done}</button><button class="iconbtn" style="display:grid" aria-label="${t.more}: ${u[0]}">${ic("more")}</button></div>`).join("")}</div><div class="gap6"></div>`;
    const blocked = () => `<div class="share"><div style="display:flex;gap:8px;align-items:center"><span class="accent" style="display:flex">${ic("share2").replace("<svg", '<svg width="20" height="20"')}</span><span class="t-labelSm">${t.bT}</span></div><div class="t-bodySm mt2">${t.bB}</div>
      <div class="acts"><button class="p t-labelLg">${t.bC}</button><button class="t-labelLg">${t.later}</button></div></div><div class="gap6"></div>`;

    // ----- BOOK-04: rows and the three blocks -----
    const row = (a) => `<button class="nr" data-open="${a.id}" aria-label="${esc(`${a.c}, ${a.s}, ${low(when(a))}`)}"><span class="grow"><span class="t-titleSm ${lineX}" style="display:${big ? "" : "block"}">${esc(a.c)}</span><span class="t-bodySm muted ${lineX}" style="display:${big ? "" : "block"}">${esc(a.s)}</span>
      ${big ? `<span class="t-labelLg accent" style="display:block">${when(a)}</span></span>` : `</span><span class="when"><span class="t-labelLg accent" style="display:block">${dayName(a.off)}</span><span class="t-labelSm muted">${a.off < 2 ? "" : wd(a.off) + ", "}${a.t}</span></span>`}${chev()}</button>`;
    const allBtn = `<button class="all t-labelLg" data-list aria-label="${t.many}: ${t.all}, ${news.length}">${t.all} (${news.length})</button>`;
    const asLine = () => { const a = news[0], n = news.length;
      return `<div class="lc" data-block><button class="nr" ${n === 1 ? `data-open="${a.id}"` : "data-list"} aria-label="${esc(`${n === 1 ? t.one : `${t.many}, ${n}`}. ${n === 1 ? "" : t.next + ": "}${low(when(a))}, ${a.c}, ${a.s}`)}"><span class="plate p36">${ic("globe")}</span>
        <span class="grow"><span class="t-titleSm" style="display:block">${title}</span><span class="t-labelSmStrong accent" style="display:block">${n === 1 ? when(a) : `${t.next}: ${low(when(a))}`}</span><span class="who t-bodySm muted ${lineX}" style="display:${big ? "" : "block"}">${esc(a.c)} · ${esc(a.s)}</span></span>${chev()}</button></div>`; };
    const asList = () => `<div class="lc" data-block><div class="head"><span class="plate p36">${ic("globe")}</span><h2 class="t-titleSm grow">${title}</h2></div>${news.slice(0, 2).map(row).join("")}${news.length > 2 ? allBtn : ""}</div>`;
    const asCard = () => `<div data-block><h2 class="t-labelLg sect" style="margin-bottom:12px">${title}</h2>${apptCard(news[0], true)}${news.length > 1 ? allBtn : ""}</div>`;
    const block = () => (!news.length ? "" : (o.v === "B" || (o.v === "A" && S.un) ? asLine() : o.v === "A" ? asList() : asCard()) + `<div class="${o.v === "C" && news.length > 1 ? "gap3" : "gap6"}"></div>`);

    // ----- screens -----
    const home = () => { const td = every.filter((a) => a.off === 0);
      return `<div class="scroll"><div class="hh"><span class="av t-titleSm">G</span><div class="grow"><div class="t-labelSm muted">${t.hi}</div><div class="t-titleLg">Günel H.</div></div><button class="iconbtn" aria-label="${t.theme}">${ic(o.theme === "dark" ? "sun" : "moon")}</button></div>
      ${block()}${S.block ? blocked() : ""}${S.un ? unclosed() : ""}
      <div class="t-labelLg sect" style="margin-bottom:12px">${t.today}</div><div class="tiles2"><div class="card"><span class="plate">${ic("calCheck")}</span><div class="t-labelSm muted">${t.cnt}</div><div class="t-titleLg mt1">${td.length + (S.un ? 1 : 0)}</div></div><div class="card"><span class="plate ok">${ic("wallet")}</span><div class="t-labelSm muted">${t.sum}</div><div class="t-titleLg mt1">${Proto.money(0)}</div></div></div>
      <div class="gap6"></div><div class="t-labelLg sect" style="margin-bottom:12px">${t.pend}</div>${td.map((a, i) => `<div ${i ? "" : "data-first"}>${apptCard(a)}</div>`).join('<div class="gap3"></div>')}</div>${nav("home")}`; };
    const list = () => `<div class="scroll" style="padding-bottom:calc(24px + var(--pad))"><div class="appbar" style="margin:0 -12px"><button class="iconbtn" style="display:grid" data-screen="home" aria-label="${t.back}">${ic("left")}</button><h1 class="t-titleLg">${title}</h1></div><div style="height:8px"></div><div class="lc">${news.map(row).join("")}</div></div>`;
    const cell = (off) => { const d = day(off), as = every.filter((a) => a.off === off), nw = as.filter((a) => a.neu && a.id[0] === "n").length, w = (d.getDay() + 6) % 7;
      return `<button class="dc${w > 4 ? " we" : ""}${off === 0 ? " today" : ""}${off === o.sel ? " sel" : ""}" data-day="${off}" aria-label="${[dm(off) + ", " + wd(off), off === 0 ? t.today : "", as.length ? t.q(as.length) : "", nw ? t.newA11y(nw) : ""].filter(Boolean).join(", ")}"><span class="c">${d.getDate()}${as.length ? `<span class="d">${"<i></i>".repeat(Math.min(3, as.length))}</span>` : ""}${nw ? (o.k === 2 ? '<span class="mk dot"></span>' : `<span class="mk">${nw}</span>`) : ""}</span></button>`; };
    const cal = () => { const s = day(o.sel), as = every.filter((a) => a.off === o.sel), mon = o.sel - ((s.getDay() + 6) % 7);
      const y = s.getFullYear(), first = new Date(y, s.getMonth(), 1), blanks = (first.getDay() + 6) % 7, days = new Date(y, s.getMonth() + 1, 0).getDate(), o1 = Math.round((first - TODAY) / 864e5);
      const grid = o.month ? "<span></span>".repeat(blanks) + Array.from({ length: days }, (_, i) => cell(o1 + i)).join("") : Array.from({ length: 7 }, (_, i) => cell(mon + i)).join("");
      return `<div class="scroll"><div class="card calc"><div class="t-labelLg" style="${o.month ? "text-align:center" : ""}">${t.monT[s.getMonth() === 11 ? 0 : 1]} ${y}</div><div class="wk t-micro muted" style="margin:12px 0 4px">${t.wd.map((x, i) => `<span class="${i > 4 ? "we" : ""}">${x}</span>`).join("")}</div>
        <div class="wk" style="row-gap:4px">${grid}</div>${o.month ? `<div class="leg t-labelSm"><span><i class="hatch"></i>${t.off}</span><span><i class="sp"></i>${t.spec}</span><span>${o.k === 2 ? '<i class="mk dot"></i>' : '<i class="mk" style="font-style:normal">1</i>'}${t.one}</span></div>` : ""}
        <button class="tog t-micro" data-month>${ic(o.month ? "up" : "down")}${o.month ? t.fold : t.month}</button></div>
        <div style="padding:16px 4px 0"><div class="t-labelLg">${o.sel === 0 ? t.today : dm(o.sel)}</div><div class="t-caption muted" style="margin-top:2px">${dm(o.sel)} · ${t.q(as.length)} · ${Proto.money(0)}</div></div>
        <button class="hours lc"><span class="plate" style="border:0">${ic("clock")}</span><span class="grow" style="border:0"><span class="t-labelLg" style="display:block">10:00 – 19:00</span><span class="t-caption muted">${t.hours}</span></span><span class="t-labelLg accent" style="border:0;font-weight:500">${t.change}</span></button>
        <div class="seg3 t-labelSmStrong"><span class="on">${t.all}</span><span>${t.done}</span><span>${t.sched}</span></div>${as.map((a) => apptCard(a)).join('<div class="gap3"></div>')}</div>${nav("cal")}`; };
    const sheet = (a) => { const r = [a.s, dm(a.off), `${a.t} – ${end(a)}`, t.dur(a.m), Proto.money(a.p)];
      return `<button class="scrim" data-close aria-label="${t.close}"></button><div class="sheet" role="dialog" aria-modal="true" aria-label="${esc(a.c)}"><div class="grab"></div><div style="display:flex;align-items:center;gap:12px"><span class="avatar">${initials(a.c)}</span><div class="grow"><div class="t-titleSm ${line}">${esc(a.c)}</div><div class="t-bodySm muted">+994 50 000-00-01</div></div></div>
        <div class="pair t-labelLg"><button>${ic("phone")}${t.call}</button><button>${ic("message")}${t.msg}</button></div><div style="display:flex;gap:6px;margin:12px 0"><span class="pill t-micro">${t.sched}</span>${a.id[0] === "n" ? onlinePill : ""}</div>
        ${r.map((x, i) => `<div class="line"><span class="t-bodyMd muted">${t.rows[i]}</span><b class="t-labelLg">${esc(x)}</b></div>`).join("")}<div class="hint t-bodySm">${ic("clock")}<span>${t.hint}</span></div>
        <div class="pair t-labelLg"><button class="out">${ic("edit")}${t.edit}</button><button class="out del">${t.cancel}</button></div></div>`; };
    const opened = o.open && [...every].find((a) => a.id === o.open);
    return `<div class="phone${big ? " big" : ""}" data-theme="${o.theme}" lang="${o.lang}" ${ib ? "" : "data-small"} style="--w:${o.w}px;--h:${h}px;--it:${it}px;--pad:${Math.max(10, ib)}px;--ts:${o.ts}"><div class="statusbar"><span>10:00</span></div>${{ home, list, cal }[o.screen]()}${opened ? sheet(opened) : ""}<div class="homebar" aria-hidden="true"></div></div>`;
  }

  // ---------- live phones ----------
  const qs = new URLSearchParams(location.search);
  const G = { theme: qs.get("theme") || "light", lang: qs.get("lang") || "az", w: +(qs.get("w") || 393), ts: +(qs.get("ts") || 1), st: qs.get("st") || "3" };
  const mkO = (x) => ({ v: "B", k: 1, screen: "home", sel: 1, month: false, open: null, seen: new Set(), ...G, ...x });
  /** Height of the block and how much of the first card of today is above the bottom bar. */
  function measure(el) {
    const r = (q) => { const e = el.querySelector(q); return e && e.getBoundingClientRect(); };
    const b = r("[data-block]"), f = r("[data-first]"), n = r(".nav");
    return { block: b ? Math.round(b.height) : 0, seen: f ? Math.max(0, Math.round(Math.min(f.bottom, n.top) - f.top)) : 0, card: f ? Math.round(f.height) : 0 };
  }
  function mount(host, o, after) {
    const draw = () => {
      const top = host.querySelector(".scroll") && o.last === o.screen ? host.querySelector(".scroll").scrollTop : 0;
      host.innerHTML = phone(o); o.last = o.screen; host.querySelector(".scroll").scrollTop = top;
      if (after) after(host, o);
    };
    host.onclick = (e) => {
      const b = e.target.closest("button"); if (!b) return; const d = b.dataset;
      if (d.open) { o.open = d.open; o.seen.add(d.open); }
      else if ("close" in d) { o.open = null; if (o.screen === "list" && STATES[o.st].n.every((_, i) => o.seen.has("n" + i))) o.screen = "home"; }
      else if ("list" in d) o.screen = "list";
      else if (d.screen) o.screen = d.screen;
      else if (d.day) o.sel = +d.day;
      else if ("month" in d) o.month = !o.month;
      else return;
      draw();
    };
    draw();
  }

  const HOME = {
    A: ["Вариант A. Список", ["Видно сразу две ближайшие записи", "Похож на блок «Bağlanmamış qeydlər», учиться нечему"], ["Самый высокий вместе с кнопкой «Hamısı»", "Рядом с «Bağlanmamış qeydlər» приходится сворачивать в одну строку: два вида одного блока"]],
    B: ["Вариант B. Одна строка", ["Одна и та же высота при 1 и при 12 записях", "Одна запись: нажатие сразу открывает карточку"], ["При двух и больше видна только ближайшая, остальные через одно нажатие"]],
    C: ["Вариант C. Карточка записи", ["Позвонить или написать клиенту можно прямо с Главной"], ["Видна только одна запись, а места занимает почти как список", "Легко спутать с карточками на сегодня ниже"]],
  };
  const CAL = {
    1: ["К1. Число на дне, плашка «Yeni»", ["Число говорит, сколько новых в этом дне", "Плашка встаёт на место «Online», карточка не растёт"], ["Число мелкое, 11 pt", "На экране 320 pt и при крупном тексте стоит вплотную к дате"]],
    2: ["К2. Точка на дне, две плашки", ["Спокойнее на вид, привычно по другим приложениям"], ["Не видно, сколько новых", "Рядом уже есть точки записей и особых часов, легко спутать", "Лишняя плашка может добавить карточке строку"]],
  };
  const words = ([, plus, minus]) => `<div class="txt"><b>Плюсы</b><ul>${plus.map((x) => `<li>${x}</li>`).join("")}</ul><b style="display:block;margin-top:8px">Минусы</b><ul>${minus.map((x) => `<li>${x}</li>`).join("")}</ul></div>`;
  const fact = (m) => `Блок: ${m.block ? m.block + " pt" : "нет"}. Первая запись на сегодня: ${m.seen >= m.card ? "видна целиком" : m.seen ? `видно ${m.seen} из ${m.card} pt` : "за нижним краем"}.`;
  const app = document.createElement("div");
  document.body.append(app);
  const add = (parent, head, o, foot, after) => { const el = document.createElement("div"); el.className = "v"; el.innerHTML = `<h3>${head}</h3><div class="host"></div>${foot || ""}`; parent.append(el); mount(el.querySelector(".host"), mkO(o), after && ((h) => after(el, h))); return el; };

  function page() {
    const seg = (key, name, opts) => `<div role="group" aria-label="${name}"><b>${name}</b>${opts.map(([v, l]) => `<button data-set="${key}:${v}" aria-pressed="${String(G[key]) === String(v)}">${l}</button>`).join("")}</div>`;
    app.innerHTML = `<div class="page"><h1>Новые онлайн-записи: что выбрать</h1><p class="lead">Клиент записался сам, на любой день. Пока мастер не открыл запись, она стоит наверху Главной и помечена в календаре. Телефоны живые: нажмите на запись, закройте карточку нажатием на затемнение, и запись уйдёт из блока. Имена вымышленные.</p>
      <div class="bar">${seg("st", "Записи", ["1", "3", "12", "td", "long", "un", "block", "0"].map((k) => [k, STATES[k].l]))}${seg("theme", "Тема", [["light", "Светлая"], ["dark", "Тёмная"]])}${seg("lang", "Язык", [["az", "AZ"], ["ru", "RU"], ["en", "EN"]])}${seg("w", "Ширина", [[320, 320], [375, 375], [393, 393], [430, 430]])}${seg("ts", "Текст", [[1, "100 %"], [2, "200 %"]])}</div>
      <section><h2>1. Блок на Главной</h2><p>Во всех вариантах блок стоит сразу под приветствием, ближайшая запись первая.</p><div class="cols" id="s1"></div></section>
      <section><h2>2. Пометка в календаре</h2><p>Выбирается отдельно, подходит к любому варианту Главной. Нажмите «Ayı göstər», чтобы увидеть месяц.</p><div class="cols" id="s2"></div></section>
      <section><h2>3. Экран «Hamısı» и карточка записи</h2><p>Экран со всеми новыми записями один для трёх вариантов. Карточка записи остаётся такой, как сейчас: услуга, день, время, звонок и отмена в ней уже есть.</p><div class="cols" id="s3"></div></section></div>`;
    const [s1, s2, s3] = ["s1", "s2", "s3"].map((i) => document.getElementById(i));
    for (const v of ["A", "B", "C"]) add(s1, HOME[v][0] + (v === "B" ? '<span class="rec">рекомендую</span>' : ""), { v }, `<p class="m" aria-live="polite"></p>${words(HOME[v])}`, (el, h) => { const m = el.querySelector(".m"); if (h.querySelector("[data-first]")) m.textContent = fact(measure(h)); });
    for (const k of [1, 2]) add(s2, CAL[k][0] + (k === 1 ? '<span class="rec">рекомендую</span>' : ""), { k, screen: "cal" }, `<div style="height:12px"></div>${words(CAL[k])}`);
    if (STATES[G.st].n.length) { add(s3, "Все новые записи", { screen: "list" }); add(s3, "Карточка записи: без изменений", { open: "n0", seen: new Set(["n0"]) }); }
    app.querySelector(".bar").onclick = (e) => { const b = e.target.closest("[data-set]"); if (!b) return; const [k, v] = b.dataset.set.split(":"); G[k] = k === "w" || k === "ts" ? +v : v; const y = scrollY; page(); scrollTo(0, y); app.querySelector(`[data-set="${b.dataset.set}"]`).focus({ preventScroll: true }); };
  }

  // ---------- boards for PNG: ?board=<name>&theme= ----------
  const BOARDS = {
    "1-home-variants": ["Главная, 3 новые записи", [["A", "B", "C"].map((v) => [HOME[v][0], { v }])]],
    "2-home-states": ["Главная, состояния", ["A", "B", "C"].map((v) => ["1", "12", "td", "long", "un", "block"].map((st) => [`${v}. ${STATES[st].l}`, { v, st }]))],
    "3-home-edge": ["Главная: узкий и широкий экран, крупный текст", ["A", "B", "C"].map((v) => [[`${v}. 320, AZ`, { v, w: 320 }], [`${v}. 320, RU, длинные имена`, { v, w: 320, lang: "ru", st: "long" }], [`${v}. 320, текст 200 %`, { v, w: 320, ts: 2 }], [`${v}. 393, текст 200 %`, { v, ts: 2 }], [`${v}. 430, EN`, { v, w: 430, lang: "en" }]])],
    "4-calendar": ["Календарь", [1, 2].map((k) => [[`${CAL[k][0]}. Неделя`, { k, screen: "cal" }], [`К${k}. Месяц`, { k, screen: "cal", month: true, st: "12" }], [`К${k}. 320, RU`, { k, screen: "cal", w: 320, lang: "ru" }], [`К${k}. 320, текст 200 %`, { k, screen: "cal", w: 320, ts: 2 }]])],
    "5-list-and-card": ["Экран «Hamısı» и карточка записи", [[["Все новые записи, 12", { screen: "list", st: "12" }], ["320, текст 200 %", { screen: "list", st: "long", w: 320, ts: 2 }], ["Карточка: без изменений", { open: "n0", seen: new Set(["n0"]) }], ["После закрытия: осталось 2", { seen: new Set(["n0"]) }], ["Новых нет: блока нет", { st: "0" }]]]],
  };
  function board(name) {
    const [head, rows] = BOARDS[name];
    app.className = "board"; app.innerHTML = `<h1>${head}</h1>`;
    for (const r of rows) { const el = document.createElement("div"); el.className = "r"; app.append(el); for (const [h, o] of r) add(el, h, o); }
  }
  window.__book04 = { measure, boards: Object.keys(BOARDS), states: Object.keys(STATES) };
  if (qs.get("board")) board(qs.get("board")); else page();
})();
