/* Public booking page sheasy.az/<slug> — UI-10 (D-31, D-33, D-34, D-43, D-44, D-48).
   VARIANT "A" = one page, sections open one after another + sticky CTA; "B" = 3 short steps with auto-advance (recommended). Mock data only. */
(function () {
  "use strict";
  const { ic, money, dur, sk, esc } = Proto;
  const A = VARIANT === "A";

  // ---------- mock data (today = 29.11.2026, bazar; master works Be–Şə) ----------
  const M = { name: "Aynur Məmmədova", sectors: ["Manikür", "Pedikür", "Kirpik"], phone: "+994 50 123-45-67", slug: "aynur-nails" };
  const SV = [
    { n: "Manikür", d: 45, p: 30 }, { n: "Gel-lak örtük", d: 60, p: 40 }, { n: "Manikür + gel-lak", d: 90, p: 60 },
    { n: "Pedikür", d: 60, p: 45 }, { n: "Kirpik artırma (klassik)", d: 120, p: 70.5 },
  ];
  const WD = Proto.WD;
  const DATES = Array.from({ length: 9 }, (_, i) => { const d = Proto.addDays(new Date(2026, 10, 29), i); return d; });
  const TIMES = ["10:00", "12:00", "12:15", "14:00", "14:15", "14:30", "16:30", "16:45", "17:00", "17:15", "17:30", "17:45", "18:00", "18:15"];
  const urlbar = `<div class="urlbar" aria-hidden="true"><div class="u t-labelMd">${ic("lock")}sheasy.az/${M.slug}</div></div>`;

  // ---------- pieces ----------
  const lang = () => `<div class="row" style="gap:0;background:var(--bg-surfaceRaised);border-radius:var(--radius-md)" role="group" aria-label="Dil">
    ${["AZ", "RU", "EN"].map((l, i) => `<button class="t-labelSmStrong" style="width:44px;height:44px;text-align:center;border-radius:var(--radius-md);${i === 0 ? "background:var(--accent-fill);color:var(--text-onAccent)" : ""}" aria-pressed="${i === 0}" lang="${l.toLowerCase()}">${l}</button>`).join("")}</div>`;
  const header = (compact) => compact
    ? `<div class="row between" style="min-height:56px;margin:0 -8px"><button class="iconbtn" aria-label="Geri" data-go="${A ? "services" : "services"}">${ic("left")}</button>
        <span class="row grow" style="gap:8px"><span class="avatar sm" style="background:var(--bg-accentSubtle);color:var(--text-accent)">AM</span><span class="t-labelLg ellipsis">${M.name}</span></span>${lang()}</div>`
    : `<div class="row between" style="min-height:56px"><span class="t-wordmark" style="font-size:20px;line-height:24px;color:var(--text-accent)" aria-label="Sheasy">Sheasy</span>${lang()}</div>
      <div class="row mt3" style="gap:16px"><span class="avatar lg">AM</span><span class="col grow"><h1 class="t-titleXl">${M.name}</h1>
        <span class="t-bodyMd muted">${M.sectors.join(" · ")}</span></span></div>`;
  const footer = `<div class="mt8 col" style="align-items:center;gap:4px;padding-bottom:8px"><span class="t-caption muted">Online qeyd: <span class="t-wordmark" style="font-size:13px">Sheasy</span></span>
    <a class="tap t-caption accent" href="#" style="min-height:44px">Məxfilik siyasəti</a></div>`;

  const serviceRows = (sel) => SV.map((s, i) => `<button class="card row mt3" style="width:100%;min-height:64px;${sel === i ? "border-color:var(--border-focus);box-shadow:0 0 0 1px var(--border-focus)" : ""}" data-go="time" aria-label="${s.n}, ${dur(s.d)}, ${money(s.p)}">
      <span class="grow col"><span class="t-titleSm">${s.n}</span><span class="t-bodySm muted">${dur(s.d)} · ${money(s.p)}</span></span>
      ${A ? `<span class="check${sel === i ? " on" : ""}" style="padding:0;min-height:0" aria-hidden="true" data-a11y-skip><span class="box" style="border-radius:50%">${sel === i ? ic("check") : ""}</span></span>` : ic("right").replace("<svg", '<svg class="chev" style="color:var(--text-secondary);width:20px;height:20px"')}</button>`).join("");

  function dateStrip(selIdx, allOff) {
    return `<div class="row between mt3"><span class="t-labelLg">Noyabr – Dekabr 2026</span></div>
      <div class="row mt2" style="gap:6px;overflow-x:auto;scrollbar-width:none;margin:0 -20px;padding:0 20px" role="listbox" aria-label="Tarix">
      ${DATES.map((d, i) => { const dis = allOff || Proto.wd(d) === 6; const on = i === selIdx && !dis;
        return `<button role="option" aria-selected="${on}" ${dis ? "disabled" : ""} class="col" style="flex:none;width:48px;height:64px;align-items:center;justify-content:center;border-radius:var(--radius-md);
          border:1px solid ${on ? "var(--accent-fill)" : "var(--border-default)"};background:${on ? "var(--accent-fill)" : dis ? "transparent" : "var(--bg-surface)"};color:${on ? "var(--text-onAccent)" : dis ? "var(--text-tertiary)" : "var(--text-primary)"}"
          aria-label="${Proto.dmy(d)}${dis ? ", boş vaxt yoxdur" : ""}"><span class="t-micro">${i === 0 ? "Bu gün" : WD[Proto.wd(d)]}</span><span class="t-titleSm" style="${dis ? "text-decoration:line-through" : ""}">${d.getDate()}</span></button>`; }).join("")}</div>`;
  }
  function timeGrid(st, sel) {
    if (st === "slotsloading") return `<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:8px" class="mt3">${Array.from({ length: 12 }, () => sk(44, "100%", "border-radius:999px")).join("")}</div>`;
    if (st === "dayempty") return `<div class="card mt3" style="text-align:center;padding:20px"><div class="t-titleMd">Bu gün üçün boş vaxt yoxdur</div>
      <button class="btn secondary sm mt3" data-go="time">Növbəti boş gün: 7 dekabr ${ic("right")}</button></div>`;
    const times = st === "slottaken" ? TIMES.filter((t) => t !== "12:00") : TIMES;
    return `<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:8px" class="mt3" role="listbox" aria-label="Vaxt">
      ${times.map((t) => `<button role="option" aria-selected="${t === sel}" class="chip t-labelLg${t === sel ? " on" : ""}" style="padding:0" data-go="formempty">${t}</button>`).join("")}</div>`;
  }
  const summary = (withEdit) => `<div class="card row" style="background:var(--bg-surfaceRaised);border-color:var(--border-default)">
      <span class="plate">${ic("scissors")}</span><span class="col grow raisedctx"><span class="t-titleSm">Manikür · ${money(30)}</span><span class="t-bodySm muted">1 dekabr, çərşənbə axşamı · 12:00 · 45 dəq</span></span>
      ${withEdit ? `<button class="btn ghost" data-go="time" aria-label="Vaxtı dəyiş">Dəyiş</button>` : ""}</div>`;
  const tzLabel = (st) => st === "tz" ? `<span class="pill neutral t-labelSm">${ic("globe")} Bakı vaxtı ilə</span>` : "";

  function form(st) {
    const invalid = st === "invalid";
    const filled = !["formempty", "invalid"].includes(st);
    const consent = filled;
    return `${Proto.field({ label: "Adınız", value: invalid ? "A" : filled ? "Leyla" : "", placeholder: "Adınız", state: invalid ? "err" : "", error: invalid ? "Adınızı düzgün daxil edin" : "", attrs: 'autocomplete="name"', disabled: st === "submitting" })}
      ${Proto.field({ label: "Telefon nömrəsi", prefix: "+994", value: invalid ? "12 345-67-89" : filled ? "55 987-65-43" : "", placeholder: "50 123-45-67", state: invalid ? "err" : "", error: invalid ? "Mobil nömrəni düzgün daxil edin" : "", cls: "mt4", attrs: 'inputmode="tel" autocomplete="tel-national"', disabled: st === "submitting" })}
      <button class="check mt3 ${consent ? "on" : ""} ${invalid ? "err" : ""}" role="checkbox" aria-checked="${consent}" style="width:100%;text-align:left">
        <span class="box">${consent ? ic("check") : ""}</span>
        <span class="t-bodySm">Adımın və telefon nömrəmin qeydiyyat üçün ustaya ötürülməsinə və Sheasy tərəfindən Avropa İttifaqındakı serverlərdə saxlanmasına razıyam (<a href="#" class="linkbtn">Məxfilik siyasəti</a>)</span></button>
      ${invalid ? `<div class="errmsg t-labelSm" style="margin-top:0">${ic("alert")}<span>Davam etmək üçün razılığı təsdiqləyin</span></div>` : ""}
      ${["captcha", "captchafail"].includes(st) ? `<div class="mt3" style="width:300px;height:65px;border:1.5px dashed var(--border-strong);border-radius:var(--radius-sm);display:flex;align-items:center;justify-content:center;gap:8px">
          ${ic("shield").replace("<svg", '<svg style="width:20px;height:20px;color:var(--text-secondary)"')}<span class="t-caption muted">Cloudflare Turnstile (yalnız captchaRequired=true)</span></div>` : ""}
      ${st === "captchafail" ? `<div class="banner err mt3">${ic("alert")}<span class="t-bodySm">Yoxlama alınmadı. Yenidən cəhd edin</span></div>` : ""}
      ${st === "limit" ? `<div class="banner err mt3">${ic("alert")}<span class="t-bodySm">Qeyd limiti keçilib. Əlavə qeyd üçün ustaya zəng edin</span></div>` : ""}
      ${st === "network" ? `<div class="banner err mt3">${ic("wifiOff")}<span class="t-bodySm grow">Xəta baş verdi. Yenidən cəhd edin</span></div>` : ""}`;
  }
  const cta = (st) => {
    const dis = ["formempty", "invalid", "limit"].includes(st);
    const label = st === "network" ? "Yenidən cəhd et" : "Qeydiyyatı təsdiqlə";
    return `<div class="bottombar" style="bottom:84px;padding-bottom:12px">
      ${A ? `<div class="row between" style="margin-bottom:8px"><span class="t-labelMd ellipsis">Manikür · 1 dek, 12:00</span><span class="t-labelLg">${money(30)}</span></div>` : ""}
      <button class="btn block${st === "submitting" ? " loading" : ""}" ${dis ? "disabled" : ""} data-go="confirmed">${label}</button></div>`;
  };

  // ---------- full-page states ----------
  function confirmed() {
    return `<div style="text-align:center;padding-top:24px"><div style="width:72px;height:72px;border-radius:50%;margin:0 auto;display:grid;place-items:center;background:var(--status-successSubtle);color:var(--status-success)">${ic("check").replace("<svg", '<svg style="width:36px;height:36px;stroke-width:2.5"')}</div>
      <h1 class="t-titleXl mt4">Qeydiyyatınız təsdiqləndi</h1><p class="t-bodyMd muted mt1">Sizi gözləyirik, Leyla!</p></div>
      <div class="card mt6">
        ${[["Usta", M.name], ["Xidmət", "Manikür · 45 dəq"], ["Tarix", "1 dekabr, çərşənbə axşamı"], ["Vaxt", "12:00"], ["Qiymət", money(30)]].map(([k, v]) =>
          `<div class="row between" style="min-height:36px"><span class="t-bodyMd muted">${k}</span><span class="t-labelLg" style="text-align:right">${v}</span></div>`).join("")}
      </div>
      <div class="card mt3"><span class="t-caption muted">Ustanın nömrəsi</span>
        <div class="row between mt1"><span class="t-titleMd">${M.phone}</span><a class="btn sm" href="tel:+994501234567">${ic("phone")} Zəng et</a></div>
        <p class="t-bodySm muted mt3 row" style="align-items:flex-start;gap:8px">${ic("info").replace("<svg", '<svg style="width:16px;height:16px;margin-top:2px"')}Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin</p></div>`;
  }
  const blocker = (icon, title, text) => `<div class="card empty mt6"><div class="big">${ic(icon)}</div><div class="t-titleMd">${title}</div>${text ? `<p class="t-bodySm muted mt2">${text}</p>` : ""}</div>`;

  // ---------- page composition ----------
  const STEP_OF = { services: 1, time: 2, slotsloading: 2, dayempty: 2, horizon: 2, tz: 2, slottaken: 2, formempty: 3, invalid: 3, form: 3, submitting: 3, captcha: 3, captchafail: 3, limit: 3, network: 3 };
  function pageB(st) {
    const step = STEP_OF[st];
    const stepper = (n, t) => `<div class="row between mt2"><h2 class="t-titleLg">${t}</h2><span class="t-labelSm muted">${n}/3</span></div>`;
    if (step === 1) return header(false) + `<div class="section">${stepper(1, "Xidmət seçin")}${serviceRows(-1)}</div>` + footer;
    if (step === 2) return header(true) + `<div class="card row mt2" style="min-height:56px"><span class="col grow"><span class="t-titleSm">Manikür</span><span class="t-bodySm muted">45 dəq · ${money(30)}</span></span><button class="btn ghost" data-go="services">Dəyiş</button></div>
      <div class="row between mt5"><h2 class="t-titleLg">Vaxt seçin</h2><span class="row" style="gap:8px">${tzLabel(st)}<span class="t-labelSm muted">2/3</span></span></div>
      ${st === "horizon" ? dateStrip(-1, true) + `<div class="card mt3" style="text-align:center;padding:20px"><div class="t-titleMd">Yaxın 30 gündə boş vaxt yoxdur</div>
          <button class="btn secondary sm mt3" data-go="services">Başqa xidmət seçin</button></div>`
        : dateStrip(st === "dayempty" ? 6 : 2) + `<div class="t-labelLg mt5">${st === "dayempty" ? "5 dekabr, şənbə" : "1 dekabr, çərşənbə axşamı"}</div>` + timeGrid(st, "")}
      ${st === "slottaken" ? Proto.toast("Bu vaxt artıq tutulub. Başqa vaxt seçin", "alert", "top") : ""}`;
    return header(true) + `<div class="row between mt2"><h2 class="t-titleLg">Məlumatlarınız</h2><span class="t-labelSm muted">3/3</span></div>
      <div class="mt3">${summary(true)}</div><div class="mt5">${form(st)}</div>`;
  }
  function pageA(st) {
    const step = STEP_OF[st];
    const num = (n, t, done) => `<div class="row mt6" style="gap:10px"><span style="width:28px;height:28px;border-radius:50%;display:grid;place-items:center;background:${done ? "var(--accent-fill)" : "var(--bg-surfaceRaised)"};color:${done ? "var(--text-onAccent)" : "var(--text-primary)"}" class="t-labelSmStrong">${done ? ic("check").replace("<svg", '<svg style="width:14px;height:14px;stroke-width:3"') : n}</span><h2 class="t-titleLg grow">${t}</h2>${n === 2 ? tzLabel(st) : ""}</div>`;
    let h = header(false);
    if (step === 1) return h + num(1, "Xidmət seçin") + serviceRows(-1) + `<div style="opacity:.5" aria-hidden="true">${num(2, "Vaxt seçin")}${num(3, "Məlumatlarınız")}</div>` + footer;
    h += num(1, "Xidmət", true) + `<div class="card row mt3" style="min-height:56px"><span class="col grow"><span class="t-titleSm">Manikür</span><span class="t-bodySm muted">45 dəq · ${money(30)}</span></span><button class="btn ghost" data-go="services">Dəyiş</button></div>`;
    if (step === 2) return h + num(2, "Vaxt seçin") + (st === "horizon" ? dateStrip(-1, true) + `<div class="card mt3" style="text-align:center;padding:20px"><div class="t-titleMd">Yaxın 30 gündə boş vaxt yoxdur</div><button class="btn secondary sm mt3" data-go="services">Başqa xidmət seçin</button></div>`
        : dateStrip(st === "dayempty" ? 6 : 2) + timeGrid(st, "")) + `<div style="opacity:.5" aria-hidden="true">${num(3, "Məlumatlarınız")}</div>` +
        (st === "slottaken" ? Proto.toast("Bu vaxt artıq tutulub. Başqa vaxt seçin", "alert", "top") : "");
    return h + num(2, "Vaxt", true) + `<div class="card row mt3" style="min-height:56px"><span class="col grow"><span class="t-titleSm">1 dekabr, çərşənbə axşamı · 12:00</span><span class="t-bodySm muted">Bakı vaxtı</span></span><button class="btn ghost" data-go="time">Dəyiş</button></div>`
      + num(3, "Məlumatlarınız") + `<div class="mt3">${form(st)}</div>`;
  }

  function render(st) {
    let body;
    if (st === "confirmed") body = confirmed() + footer;
    else if (st === "unavailable") body = header(false) + blocker("calOff", "Usta hazırda online qeyd qəbul etmir", "") + footer;
    else if (st === "notfound") body = `<div class="row between" style="min-height:56px"><span class="t-wordmark" style="font-size:20px;line-height:24px;color:var(--text-accent)">Sheasy</span>${lang()}</div>`
      + blocker("search", "Səhifə tapılmadı", "Linki yoxlayın və ya ustadan yenisini istəyin") + footer;
    else body = A ? pageA(st) : pageB(st);
    const step = STEP_OF[st];
    const scroll = A && step === 3 ? 'data-scroll-bottom="1"' : "";
    return `${Proto.statusbar()}<main class="scroll" ${scroll}>${body}${step === 3 ? "<div style='height:" + (A ? 80 : 20) + "px'></div>" : ""}</main>${step === 3 ? cta(st) : ""}${urlbar}`;
  }

  const COPY = [
    ["Xidmət seçin · Vaxt seçin · Məlumatlarınız", "Выберите услугу · Выберите время · Ваши данные", "Choose a service · Choose a time · Your details"],
    ["45 dəq · 30 ₼ · 1 saat 30 dəq", "45 мин · 30 ₼ · 1 ч 30 мин", "45 min · 30 ₼ · 1 h 30 min"],
    ["Dəyiş", "Изменить", "Change"],
    ["Bu gün (в ленте дат)", "Сегодня", "Today"],
    ["Bu gün üçün boş vaxt yoxdur · Növbəti boş gün: {date}", "На этот день свободного времени нет · Ближайший свободный день: {date}", "No free time on this day · Next free day: {date}"],
    ["Yaxın 30 gündə boş vaxt yoxdur · Başqa xidmət seçin", "В ближайшие 30 дней свободного времени нет · Выберите другую услугу", "No free time in the next 30 days · Choose another service"],
    ["Bakı vaxtı ilə", "По бакинскому времени", "Baku time"],
    ["Adınız · Telefon nömrəsi", "Ваше имя · Номер телефона", "Your name · Phone number"],
    ["Adımın və telefon nömrəmin qeydiyyat üçün ustaya ötürülməsinə və Sheasy tərəfindən Avropa İttifaqındakı serverlərdə saxlanmasına razıyam (Məxfilik siyasəti)", "Я согласен(на) на передачу моего имени и телефона мастеру для записи и их хранение Sheasy на серверах в Европейском союзе (Политика конфиденциальности)", "I agree that my name and phone number are shared with the master for this booking and stored by Sheasy on servers in the European Union (Privacy Policy)"],
    ["Qeydiyyatı təsdiqlə", "Подтвердить запись", "Confirm booking"],
    ["Adınızı düzgün daxil edin · Mobil nömrəni düzgün daxil edin · Davam etmək üçün razılığı təsdiqləyin", "Введите имя корректно · Введите корректный мобильный номер · Подтвердите согласие, чтобы продолжить", "Enter a valid name · Enter a valid mobile number · Confirm consent to continue"],
    ["Bu vaxt artıq tutulub. Başqa vaxt seçin", "Это время уже занято. Выберите другое", "This time is already taken. Choose another"],
    ["Qeyd limiti keçilib. Əlavə qeyd üçün ustaya zəng edin", "Превышен лимит записей. Для новой записи позвоните мастеру", "Booking limit reached. Call the master to book"],
    ["Yoxlama alınmadı. Yenidən cəhd edin", "Проверка не пройдена. Попробуйте снова", "Verification failed. Try again"],
    ["Xəta baş verdi. Yenidən cəhd edin · Yenidən cəhd et", "Произошла ошибка. Попробуйте снова · Повторить", "Something went wrong. Try again · Try again"],
    ["Qeydiyyatınız təsdiqləndi · Sizi gözləyirik, {name}!", "Ваша запись подтверждена · Ждём вас, {name}!", "Your booking is confirmed · See you soon, {name}!"],
    ["Usta · Xidmət · Tarix · Vaxt · Qiymət · Ustanın nömrəsi", "Мастер · Услуга · Дата · Время · Цена · Номер мастера", "Master · Service · Date · Time · Price · Master's number"],
    ["Zəng et", "Позвонить", "Call"],
    ["Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin", "Чтобы отменить или перенести, позвоните мастеру", "To cancel or reschedule, call the master"],
    ["Usta hazırda online qeyd qəbul etmir", "Мастер сейчас не принимает онлайн-записи", "The master is not accepting online bookings right now"],
    ["Səhifə tapılmadı · Linki yoxlayın və ya ustadan yenisini istəyin", "Страница не найдена · Проверьте ссылку или попросите у мастера новую", "Page not found · Check the link or ask the master for a new one"],
    ["Online qeyd: Sheasy · Məxfilik siyasəti", "Онлайн-запись: Sheasy · Политика конфиденциальности", "Online booking: Sheasy · Privacy Policy"],
  ];
  const S = [["services", "1. Услуги (default)"], ["time", "2. Дата и время"], ["slotsloading", "Слоты: загрузка"], ["dayempty", "День без слотов"], ["horizon", "Нет слотов на 30 дней"],
    ["tz", "Часовой пояс ≠ Баку"], ["slottaken", "Слот только что заняли (тост)"], ["formempty", "3. Форма пустая"], ["invalid", "Форма с ошибками"], ["form", "Форма заполнена"],
    ["submitting", "Отправка"], ["captcha", "Turnstile включён"], ["captchafail", "Turnstile: ошибка"], ["limit", "Любой лимит (429)"], ["network", "Нет сети / 5xx"],
    ["confirmed", "Подтверждено"], ["unavailable", "Не принимает записи"], ["notfound", "404 мастер не найден"]];
  Proto.start({
    kind: "web", defaultTheme: "light",
    title: `Страница записи sheasy.az/&lt;slug&gt; · вариант ${VARIANT}`,
    intro: A ? "UI-10 · Вариант A: всё на одной странице, секции 1–3 открываются по очереди, внизу липкая панель с итогом и кнопкой."
      : "UI-10 · Вариант B (рекомендую): 3 коротких шага с автопереходом — тап по услуге → шаг 2, тап по времени → шаг 3. Без кнопок «Далее». Назад = шаг назад (history).",
    screens: [{ id: "page", name: "sheasy.az/aynur-nails", task: "UI-10", states: S, render, copy: COPY,
      note: "Веб по умолчанию светлый (UI-10). Тёмная — через prefers-color-scheme, если утвердят (токены те же). Турникет (Turnstile) показан пунктирной заглушкой 300×65 — реальный виджет только при captchaRequired=true. Honeypot-поле «website» невидимо и в макете не показано.",
      bind: (el) => { const s = el.querySelector("[data-scroll-bottom]"); if (s) s.scrollTop = s.scrollHeight; } }],
  });
})();
