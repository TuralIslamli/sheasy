/* FB-08 · Public booking page sheasy.az/<slug> — before (current code) / after. Colours unchanged.
   After: bigger pressable targets with pressed/disabled states, sticky action bar with the choice summary,
   day ribbon 60×76 with "has slots" dot, times as horizontal rows by part of day, tighter vertical rhythm. Mock data only. */
(function () {
  "use strict";
  const { ic, money, dur, sk, WD, WDF, wd, addDays, dmy } = Proto;

  // ---------- mock (today = Cümə 18.12.2026; master works Be–Şə, Sunday closed) ----------
  const M = { name: "Aynur Məmmədova", sectors: "Manikür / Pedikür · Kirpik / Qaş", slug: "aynur-nails" };
  const SV = [{ n: "Manikür", d: 45, p: 30 }, { n: "Gel-lak örtük", d: 60, p: 40 }, { n: "Manikür + gel-lak", d: 90, p: 60 },
    { n: "Pedikür", d: 60, p: 45 }, { n: "Kirpik artırma (klassik)", d: 120, p: 70.5 }];
  const SEL = SV[2];
  const TODAY = new Date(2026, 11, 18);
  const DAYS = Array.from({ length: 14 }, (_, i) => addDays(TODAY, i));
  const closed = (d) => wd(d) === 6;
  const GROUPS = [["sun", "Səhər", ["10:00", "10:30", "11:00", "11:30"]], ["sun", "Gündüz", ["12:00", "13:30", "14:00", "14:30", "15:00"]],
    ["moon", "Axşam", ["17:00", "17:30", "18:00", "18:30", "19:00"]]];
  const ALL = GROUPS.flatMap((g) => g[2]);
  const longDate = (d) => `${WDF[wd(d)]}, ${dmy(d)}`;
  const urlbar = `<div class="urlbar" aria-hidden="true"><div class="u t-labelMd">${ic("lock")}sheasy.az/${M.slug}</div></div>`;
  const lang = () => `<div class="row" style="gap:0;background:var(--bg-surfaceRaised);border-radius:var(--radius-md)" role="group" aria-label="Dil">
    ${["AZ", "RU", "EN"].map((l, i) => `<button class="t-labelSmStrong" style="width:44px;height:44px;text-align:center;border-radius:var(--radius-md);${i === 0 ? "background:var(--accent-fill);color:var(--text-onAccent)" : ""}" aria-pressed="${i === 0}">${l}</button>`).join("")}</div>`;

  // ====================== BEFORE ======================
  const bHeadFull = `<div class="row between" style="min-height:56px"><span class="t-wordmark" style="font-size:20px;line-height:24px;color:var(--text-accent)">Sheasy</span>${lang()}</div>
    <div class="row mt3" style="gap:16px"><span class="avatar lg">AM</span><span class="col grow"><h1 class="t-titleXl">${M.name}</h1><span class="t-bodyMd muted">${M.sectors}</span></span></div>`;
  const bHeadCompact = `<div class="row between" style="min-height:56px;margin:0 -8px"><button class="iconbtn" aria-label="Geri">${ic("left")}</button>
    <span class="row grow" style="gap:8px"><span class="avatar sm" style="background:var(--bg-accentSubtle);color:var(--text-accent)">AM</span><span class="t-labelLg ellipsis">${M.name}</span></span>${lang()}</div>`;
  function before(st) {
    if (st === "svc") return `<div class="scroll" style="padding-top:32px">${bHeadFull}
      <div class="row between mt6" style="margin-bottom:12px"><h2 class="t-titleLg">Xidmət seçin</h2><span class="t-caption muted">1/3</span></div>
      <div class="col" style="gap:12px">${SV.map((s) => `<button class="b-svc"><span class="col grow"><span class="t-labelLg ellipsis" style="font-weight:700">${s.n}</span><span class="t-bodySm muted">${dur(s.d)} · ${money(s.p)}</span></span><span class="chev">${ic("right")}</span></button>`).join("")}</div></div>${urlbar}`;
    if (st === "time") return `<div class="scroll" style="padding-top:32px">${bHeadCompact}
      <div class="b-svc mt2"><span class="col grow"><span class="t-labelLg" style="font-weight:700">${SEL.n}</span><span class="t-bodySm muted">${dur(SEL.d)} · ${money(SEL.p)}</span></span><button class="btn ghost">Dəyiş</button></div>
      <div class="row between mt5"><h2 class="t-titleLg">Vaxt seçin</h2><span class="t-caption muted">2/3</span></div>
      <div class="t-labelMd mt3" style="margin-bottom:8px">Dekabr 2026 – Yanvar 2027</div>
      <div class="b-days">${DAYS.map((d, i) => `<button class="b-day${i === 0 ? " on" : closed(d) ? " off" : ""}" ${closed(d) ? "disabled" : ""} aria-label="${longDate(d)}" data-a11y-skip><span class="t-micro">${i === 0 ? "Bu gün" : WD[wd(d)]}</span><b class="t-labelLg">${d.getDate()}</b></button>`).join("")}</div>
      <h3 class="t-labelMd mt5">${longDate(TODAY)}</h3>
      <div class="b-slots mt3">${ALL.map((t) => `<button class="b-slot t-labelMd">${t}</button>`).join("")}</div>
      <p class="t-caption muted mt4">Vaxta toxunan kimi növbəti addıma keçir — seçim görünmür, geri qaytarmaq üçün «Geri».</p></div>${urlbar}`;
    // form
    return `<div class="scroll" style="padding-top:32px;padding-bottom:24px">${bHeadCompact}
      <div class="row between mt2"><h2 class="t-titleLg">Məlumatlarınız</h2><span class="t-caption muted">3/3</span></div>
      <div class="b-svc mt3" style="background:var(--bg-surfaceRaised);box-shadow:none"><span class="col grow"><span class="t-labelLg" style="font-weight:700">${SEL.n} · ${money(SEL.p)}</span><span class="t-bodySm muted">${dmy(TODAY)} · 14:30 · ${dur(SEL.d)}</span></span><button class="btn ghost">Dəyiş</button></div>
      <div class="mt5">${Proto.field({ label: "Adınız", value: "" })}</div><div class="mt4">${Proto.field({ label: "Telefon nömrəsi", prefix: "+994", placeholder: "50 123-45-67" })}</div>
      <button class="check mt3" role="checkbox" aria-checked="false"><span class="box"></span><span class="t-bodySm">Adımın və telefon nömrəmin qeydiyyat üçün ustaya ötürülməsinə və Sheasy tərəfindən Avropa İttifaqındakı serverlərdə saxlanmasına razıyam <span class="linkbtn">Məxfilik siyasəti</span></span></button>
      <div style="margin:24px -20px 0;padding:12px 20px 24px;border-top:1px solid var(--border-default)"><button class="btn block" disabled>Qeydiyyatı təsdiqlə</button></div>
      <p class="t-caption muted mt2">Düymə sticky-dir, amma bağlı olanda niyə bağlı olduğu yazılmır; seçilmiş vaxt yalnız yuxarıdakı kartdadır.</p></div>${urlbar}`;
  }

  // ====================== AFTER ======================
  const aHead = (step, back = true) => `<div class="a-head"><div class="bar">${back ? `<button class="iconbtn press" aria-label="Geri" data-go="${step === 3 ? "time" : "svc"}">${ic("left")}</button>` : '<span style="width:8px"></span>'}
    <span class="avatar sm" style="background:var(--bg-accentSubtle);color:var(--text-accent)">AM</span><span class="col grow" style="min-width:0"><span class="t-labelLg ellipsis">${M.name}</span><span class="t-caption muted">Addım ${step} / 3</span></span>${lang()}</div>
    <div class="a-prog" aria-hidden="true">${[1, 2, 3].map((i) => `<i class="${i <= step ? "done" : ""}"></i>`).join("")}</div></div>`;
  const sum = (to) => `<div class="a-sum"><span class="col grow" style="min-width:0"><span class="t-labelLg ellipsis">${SEL.n}</span><span class="t-bodySm" style="color:var(--text-primary)">${dur(SEL.d)} · ${money(SEL.p)}</span></span><button class="btn ghost sm press" data-go="${to}">Dəyiş</button></div>`;
  const cta = (o) => `<div class="a-cta">${o.line ? `<div class="sumline"><span class="t-labelMd ellipsis">${o.line}</span><span class="t-labelLg">${money(SEL.p)}</span></div>` : ""}
    <button class="btn xl press${o.pressed ? " is-pressed press-mark" : ""}${o.loading ? " loading" : ""}" ${o.disabled ? "disabled" : ""} ${o.go ? `data-go="${o.go}"` : ""}>${o.label}${o.disabled || o.loading ? "" : ic("right")}</button>
    ${o.hint ? `<div class="hint t-caption">${ic("info")}<span>${o.hint}</span></div>` : ""}</div>`;

  const svcPage = (pressed, address = "") => `<div class="scroll" style="padding-top:20px;padding-bottom:120px"><div class="row between" style="min-height:56px"><span class="t-wordmark" style="font-size:20px;line-height:24px;color:var(--text-accent)">Sheasy</span>${lang()}</div>
        <div class="row mt2" style="gap:16px"><span class="avatar lg">AM</span><span class="col grow"><h1 class="t-titleXl">${M.name}</h1><span class="t-bodyMd muted">${M.sectors}</span></span></div>${address}
        <div class="a-prog mt5" style="padding:0" aria-hidden="true"><i class="done"></i><i></i><i></i></div>
        <div class="row between mt4" style="margin-bottom:12px"><h2 class="t-titleLg">Xidmət seçin</h2><span class="t-caption muted">Addım 1 / 3</span></div>
        <div class="col" style="gap:10px">${SV.map((s, i) => `<button class="a-svc press${pressed && i === 2 ? " is-pressed press-mark" : ""}" data-go="time"><span class="col grow" style="min-width:0"><span class="t-labelLg">${s.n}</span><span class="t-bodySm muted">${ic("clock").replace("<svg", '<svg style="width:12px;height:12px;vertical-align:-1px;margin-right:4px"')}${dur(s.d)}</span></span>
          <span class="price t-labelLg">${money(s.p)}</span><span class="go" aria-hidden="true">${ic("right")}</span></button>`).join("")}</div>
        <div class="col mt6" style="align-items:center;gap:4px"><span class="t-caption muted">Online qeyd: <span class="t-wordmark" style="font-size:13px">Sheasy</span></span><a class="tap t-caption accent" href="#">Məxfilik siyasəti</a></div></div>${urlbar}`;

  function after(st, S) {
    if (st === "svc" || st === "svcpressed") return svcPage(st === "svcpressed");
    if (st.startsWith("form") || st === "submitting") {
      const ready = st !== "formempty";
      return `<div class="scroll" style="padding-top:0;padding-bottom:200px">${aHead(3)}
        <div class="a-sum mt2"><span class="col grow" style="min-width:0"><span class="t-labelLg ellipsis">${SEL.n} · ${money(SEL.p)}</span><span class="t-bodySm" style="color:var(--text-primary)">${longDate(TODAY)} · 14:30 · ${dur(SEL.d)}</span></span><button class="btn ghost sm press" data-go="time">Dəyiş</button></div>
        <h2 class="t-titleLg mt5">Məlumatlarınız</h2>
        <div class="a-field mt3">${Proto.field({ label: "Adınız", value: ready ? "Leyla" : "", state: st === "formempty" ? "focus" : "", attrs: 'autocomplete="name"' })}</div>
        <div class="a-field">${Proto.field({ label: "Telefon nömrəsi", prefix: "+994", placeholder: "50 123-45-67", value: ready ? "50 987-65-43" : "", attrs: 'inputmode="tel"' })}</div>
        <button class="a-check press${ready ? " on" : ""}" role="checkbox" aria-checked="${ready}"><span class="box">${ready ? ic("check") : ""}</span><span class="t-bodySm muted" style="color:var(--text-primary)">Adımın və telefon nömrəmin qeydiyyat üçün ustaya ötürülməsinə və Sheasy tərəfindən Avropa İttifaqındakı serverlərdə saxlanmasına razıyam. <span class="linkbtn">Məxfilik siyasəti</span></span></button></div>
        ${cta({ label: "Qeydiyyatı təsdiqlə", disabled: !ready, loading: st === "submitting", hint: ready ? "" : "Telefon nömrəsini yazın və razılığı qeyd edin", line: `${dmy(TODAY)} · 14:30` })}${urlbar}`;
    }
    // time step
    if (S.key !== st) { S.key = st; S.day = 0; S.slot = st === "timenone" || st === "loading" ? null : "14:30"; }
    const d = DAYS[S.day];
    const loading = st === "loading";
    const rows = loading ? GROUPS.map(([i, g]) => `<div class="a-group"><div class="gh t-labelMd">${ic(i)}${g}</div><div class="row" style="gap:8px">${[1, 2, 3, 4].map(() => sk(48, "84px", "border-radius:var(--radius-md);flex:none")).join("")}</div></div>`).join("")
      : GROUPS.map(([i, g, ts]) => `<div class="a-group"><div class="gh t-labelMd">${ic(i)}${g}<span class="t-caption">· ${ts.length} vaxt</span></div>
        <div class="a-rowwrap"><div class="a-row" role="listbox" aria-label="${g}">${ts.map((t) => `<button class="a-slot press t-labelLg${S.slot === t ? " on" : ""}${st === "pressed" && t === "18:00" ? " is-pressed press-mark" : ""}" role="option" aria-selected="${S.slot === t}" data-slot="${t}">${t}</button>`).join("")}</div></div></div>`).join("");
    return `<div class="scroll" style="padding-top:0;padding-bottom:210px">${aHead(2)}
      <div class="mt2">${sum("svc")}</div>
      <div class="a-month mt3"><h2 class="t-titleLg">Vaxt seçin</h2><span class="t-labelMd muted">Dekabr 2026</span></div>
      <div class="a-days" role="listbox" aria-label="Gün">${DAYS.map((x, i) => { const off = closed(x);
        return `<button class="a-day press${i === S.day ? " on" : ""}${off ? " off" : ""}" ${off ? "disabled" : ""} role="option" aria-selected="${i === S.day}" aria-label="${longDate(x)}${off ? ", bağlıdır" : ""}" data-day="${i}">
          <span class="t-micro">${i === 0 ? "Bu gün" : i === 1 ? "Sabah" : WD[wd(x)]}</span><b class="t-titleMd">${x.getDate()}</b>${off ? '<span class="t-micro">Bağlı</span>' : '<span class="dot" aria-hidden="true"></span>'}</button>`; }).join("")}</div>
      <div class="t-labelMd muted mt2">${longDate(d)}</div>${rows}</div>
      ${cta(S.slot ? { label: "Davam et", go: "formempty", line: `${longDate(d)} · ${S.slot}`, pressed: st === "pressed" } : { label: "Davam et", disabled: true, hint: "Yuxarıdan uyğun vaxtı seçin" })}${urlbar}`;
  }
  // ====================== FB-11: address ======================
  const ADDR = "Nümunə küç. 12, «Çinar» kafesinin yanı";
  const ADDR200 = "Nümunə rayonu, Çinar yaşayış massivi, Nümunə küçəsi 12A, 3-cü blok, 4-cü mərtəbə, mənzil 58. Giriş həyət tərəfdən, «Lalə» gül dükanının yanındakı ağ qapı, domofon 58, avtobus dayanacağından 200 m sağa";
  const pin = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0"/><circle cx="12" cy="10" r="3"/></svg>'; // Lucide map-pin
  const mapHref = (a) => `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(a)}`;
  const mapLink = (a, cls) => `<a class="${cls}" href="${mapHref(a)}" target="_blank" rel="noopener noreferrer">`;
  const pageAddress = (a) => `<div class="b11-addr mt3">${pin}<div class="grow"><p class="t-bodyMd"><bdi>${Proto.esc(a)}</bdi></p>${mapLink(a, "tap t-labelMd accent")}Xəritədə aç</a></div></div>`;
  const small = (n) => `<svg style="width:${n}px;height:${n}px;margin-top:2px"`;
  const confirmed = (a) => `<div class="scroll" style="padding-top:20px;padding-bottom:40px"><div style="text-align:center;padding-top:24px"><div style="width:72px;height:72px;border-radius:50%;margin:0 auto;display:grid;place-items:center;background:var(--status-successSubtle);color:var(--status-success)">${ic("check").replace("<svg", '<svg style="width:36px;height:36px;stroke-width:2.5"')}</div>
      <h1 class="t-titleXl mt4">Qeydiyyatınız təsdiqləndi</h1><p class="t-bodyMd muted mt1">Sizi gözləyirik, Leyla!</p></div>
      <div class="card mt6">${[["Usta", M.name], ["Xidmət", `${SEL.n} · ${dur(SEL.d)}`], ["Tarix", `${dmy(TODAY)}, ${WDF[wd(TODAY)].toLocaleLowerCase("az")}`], ["Vaxt", "14:30"], ["Qiymət", money(SEL.p)]].map(([k, v]) =>
        `<div class="row between" style="min-height:36px"><span class="t-bodyMd muted">${k}</span><span class="t-labelLg" style="text-align:right">${v}</span></div>`).join("")}</div>
      ${a ? `<div class="card mt3"><span class="t-caption muted">Ünvan</span><p class="t-labelLg b11-text mt1"><bdi>${Proto.esc(a)}</bdi></p>${mapLink(a, "btn sm secondary mt3 press")}${pin} Xəritədə aç</a></div>` : ""}
      <div class="card mt3"><span class="t-caption muted">Ustanın nömrəsi</span>
        <div class="row between mt1"><span class="t-titleMd">+994 50 000-00-07</span><a class="btn sm" href="tel:+994500000007">${ic("phone")} Zəng et</a></div>
        <p class="t-bodySm muted mt3 row" style="align-items:flex-start;gap:8px">${ic("info").replace("<svg", small(16))}Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin</p></div></div>${urlbar}`;
  function address(st) {
    Proto.P.phone.classList.toggle("w360", st.endsWith("360"));
    const a = st.endsWith("none") ? "" : st.endsWith("short") ? ADDR : ADDR200;
    return st.startsWith("page") ? svcPage(false, a && pageAddress(a)) : confirmed(a);
  }

  const bindAfter = (el, st, S, ctx) => {
    el.querySelectorAll("[data-day]").forEach((b) => b.addEventListener("click", () => { S.day = +b.dataset.day; ctx.rerender(); }));
    el.querySelectorAll("[data-slot]").forEach((b) => b.addEventListener("click", () => { S.slot = b.dataset.slot; ctx.rerender(); }));
  };

  const COPY = [
    ["Addım 2 / 3", "Шаг 2 / 3", "Step 2 / 3"],
    ["Vaxt seçin · Dekabr 2026", "Выберите время · Декабрь 2026", "Choose a time · December 2026"],
    ["Bu gün · Sabah · Bağlı", "Сегодня · Завтра · Закрыто", "Today · Tomorrow · Closed"],
    ["Səhər · Gündüz · Axşam · 5 vaxt", "Утро · День · Вечер · 5 слотов", "Morning · Afternoon · Evening · 5 times"],
    ["Davam et", "Продолжить", "Continue"],
    ["Yuxarıdan uyğun vaxtı seçin", "Выберите подходящее время выше", "Pick a suitable time above"],
    ["Qeydiyyatı təsdiqlə", "Подтвердить запись", "Confirm booking"],
    ["Telefon nömrəsini yazın və razılığı qeyd edin", "Введите номер телефона и отметьте согласие", "Enter your phone number and tick the consent"],
    ["Dəyiş", "Изменить", "Change"],
  ];
  Proto.start({
    kind: "web", defaultTheme: "light",
    title: "FB-08 · Страница записи sheasy.az/&lt;slug&gt; · до / после",
    intro: "Слева в списке: «До» — как сейчас в apps/web; «После» — предложение. Цвета те же (токены). Меняются кнопки, прокрутка, отступы и отклик. В «После» тапайте по дням и времени.",
    screens: [
      { id: "after", name: "После (предложение)", task: "FB-08", copy: COPY, render: after, bind: bindAfter,
        states: [["svc", "1. Услуги"], ["svcpressed", "1. Услуги: pressed (карточка)"], ["timenone", "2. Время не выбрано — CTA disabled"], ["time", "2. Время выбрано — CTA активна"],
          ["pressed", "2. Pressed: слот и CTA"], ["loading", "2. Загрузка слотов"], ["formempty", "3. Форма пустая — CTA disabled + подсказка"], ["form", "3. Форма заполнена"], ["submitting", "3. Отправка"]],
        note: "Главное: (1) липкая панель внизу на шагах 2–3 — итог выбора + большая кнопка 56 px, всегда над панелью браузера; (2) выбор времени больше не уводит сразу на шаг 3 — слот подсвечивается, можно передумать; (3) дни 60×76 с точкой «есть места», выходной — «Bağlı», а не зачёркнутое число; (4) время по группам Səhər/Gündüz/Axşam горизонтальными лентами — шаг 2 помещается в один экран; (5) у всего тапаемого одинаковый pressed (scale .97 + фон), disabled объясняет, чего не хватает. Пунктир — только маркер pressed в демо." },
      { id: "before", name: "До (сейчас в apps/web)", task: "для сравнения", render: before,
        states: [["svc", "1. Услуги"], ["time", "2. Время"], ["form", "3. Форма"]],
        note: "Снято с кода apps/web/src/components/booking/* (ServiceList, TimeStep, BookingForm). Серая подпись внизу экрана — комментарий дизайнера, не UI." },
      { id: "address", name: "Адрес мастера", task: "FB-11", render: address,
        copy: [["Ünvan", "Адрес", "Address"], ["Xəritədə aç", "Открыть на карте", "Open in maps"]],
        states: [["page_short", "Страница: адрес открыт всем"], ["page_none", "Страница: адреса нет или он закрыт"], ["page_long", "Страница: 200 знаков"], ["page_360", "Страница: 200 знаков, 360 px"],
          ["conf_short", "Подтверждение: адрес"], ["conf_none", "Подтверждение: адреса нет"], ["conf_long", "Подтверждение: 200 знаков"], ["conf_360", "Подтверждение: 200 знаков, 360 px"]],
        note: "На странице адрес есть, только если мастер включил «Hamı görsün». В подтверждении адрес есть всегда, когда мастер его заполнил. Нет адреса — нет ни блока, ни пустого места. Ссылка открывает Google Maps в новой вкладке." },
    ],
  });
})();
