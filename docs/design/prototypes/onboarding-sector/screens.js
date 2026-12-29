/* FB-03 · Onboarding step 1/3 «İxtisasınız nədir?» (A-onboarding, D-91). Multi-select, 10 sectors = OpenAPI `Sector`.
   VARIANT "A" = illustrated cards, "B" = colour tiles with a pop on select, "C" = live preview of the booking page + icon chips (recommended).
   Mock data only. Tap a sector to toggle it. */
(function () {
  "use strict";
  const { ic, esc } = Proto;
  const V = VARIANT;

  // Glyphs: 24-grid line art in Lucide style (stroke 2). Flutter: Lucide where it exists, custom SVG for the rest (see README).
  const G = {
    manicure: '<path d="M10 2.5h4v4h-4z"/><path d="M9 6.5h6v3H9z"/><rect x="6.5" y="9.5" width="11" height="12" rx="3"/><path d="M9.5 14.5h5"/>',
    hair_cut: '<circle cx="6" cy="6" r="3"/><path d="M8.12 8.12 12 12"/><path d="M20 4 8.12 15.88"/><circle cx="6" cy="18" r="3"/><path d="M14.8 14.8 20 20"/>',
    hair_color: '<path d="M12 2.5s6.5 7 6.5 11.5a6.5 6.5 0 0 1-13 0C5.5 9.5 12 2.5 12 2.5z"/><path d="M9 14.5a3 3 0 0 0 3 3"/>',
    eyelash: '<path d="M5 7.5c2-1.5 4.5-2.2 7-2.2s5 .7 7 2.2"/><path d="M3 12c2.5 3 5.5 4.5 9 4.5s6.5-1.5 9-4.5"/><path d="M6 15.4 4.6 18"/><path d="M10 16.4 9.6 19.5"/><path d="m14 16.4.4 3.1"/><path d="m18 15.4 1.4 2.6"/>',
    cosmetology: '<path d="M10 2.5h4"/><path d="M12 2.5v4"/><rect x="8" y="6.5" width="8" height="3.5" rx="1"/><path d="M8.5 10h7v9.5a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2z"/><path d="M11 14.5h2"/>',
    massage: '<ellipse cx="12" cy="18.5" rx="8" ry="2.5"/><ellipse cx="12" cy="12.8" rx="5.5" ry="2"/><ellipse cx="12" cy="8" rx="3.2" ry="1.5"/><path d="M12 6.5c0-2 1-3.5 3-4"/>',
    makeup: '<path d="M8 21.5h8"/><rect x="8" y="12.5" width="8" height="9" rx="1"/><path d="M9.5 12.5V7.8L14.5 4v8.5"/>',
    barber: '<path d="M8 2.5h8"/><path d="M8 21.5h8"/><rect x="9" y="4.5" width="6" height="15" rx="3"/><path d="m9 9.5 6-3"/><path d="m9 14 6-3"/><path d="m9 18.5 6-3"/>',
    tattoo: '<circle cx="12" cy="5" r="2.2"/><path d="M12 7.2v14"/><path d="M5 13.5a7 7 0 0 0 14 0"/><path d="M8.5 11h7"/>',
    other: '<path d="m12 3-1.9 5.8a2 2 0 0 1-1.3 1.3L3 12l5.8 1.9a2 2 0 0 1 1.3 1.3L12 21l1.9-5.8a2 2 0 0 1 1.3-1.3L21 12l-5.8-1.9a2 2 0 0 1-1.3-1.3Z"/>',
  };
  const glyph = (c) => `<span class="glyph" aria-hidden="true"><svg viewBox="0 0 24 24">${G[c]}</svg></span>`;
  // [code, AZ, RU, EN, light bg (100), fill/ink (700), dark ink (300)] — hues only used by variant B
  const SEC = [
    ["manicure", "Manikür / Pedikür", "Маникюр / Педикюр", "Manicure / Pedicure", "#FFE4E6", "#BE123C", "#FDA4AF"],
    ["hair_cut", "Saç kəsmə / Düzəltmə", "Стрижка / Укладка", "Haircut / Styling", "#E0E7FF", "#4338CA", "#A5B4FC"],
    ["hair_color", "Saç boyama", "Окрашивание волос", "Hair coloring", "#FAE8FF", "#A21CAF", "#F0ABFC"],
    ["eyelash", "Kirpik / Qaş", "Ресницы / Брови", "Eyelashes / Brows", "#EDE9FE", "#6D28D9", "#C4B5FD"],
    ["cosmetology", "Kosmetologiya", "Косметология", "Cosmetology", "#CCFBF1", "#0F766E", "#5EEAD4"],
    ["massage", "Masaj / SPA", "Массаж / СПА", "Massage / SPA", "#D1FAE5", "#047857", "#6EE7B7"],
    ["makeup", "Makiyaj / Vizaj", "Макияж / Визаж", "Makeup / Visage", "#FFEDD5", "#C2410C", "#FDBA74"],
    ["barber", "Bərbər", "Барбер", "Barber", "#E0F2FE", "#0369A1", "#7DD3FC"],
    ["tattoo", "Döymə / Piersinq", "Тату / Пирсинг", "Tattoo / Piercing", "#FEF3C7", "#B45309", "#FCD34D"],
    ["other", "Digər", "Другое", "Other", "#E2E8F0", "#475569", "#CBD5E1"],
  ];
  const PRESET = { empty: [], some: ["manicure", "eyelash"], many: ["manicure", "eyelash", "makeup", "cosmetology", "other"], saving: ["manicure", "eyelash"], error: ["manicure", "eyelash"], now: [] };

  const sb = Proto.statusbar;
  const progress = `<span class="progress3" role="img" aria-label="Addım 1 / 3"><i class="cur"></i><i></i><i></i></span>`;
  const TITLE = "İxtisasınız nədir?";
  const SUB = { A: "İşlədiyiniz sahələri seçin. Online qeyd səhifənizdə göstəriləcək", B: "İşlədiyiniz sahələri seçin. Online qeyd səhifənizdə göstəriləcək",
    C: "Lazım olan qədər sahə seçin. Müştərilər bunu səhifənizdə görəcək" };

  function shell(body, sel, st, sub, footExtra = "") {
    const saving = st === "saving";
    const n = sel.length;
    const label = n ? `Davam et · ${n} seçilib` : "Ən azı birini seçin";
    return `${sb()}<div class="scroll no-nav" style="padding-bottom:180px">
      <div class="onb-bar"><span style="width:44px"></span>${progress}<span style="width:44px"></span></div>
      <h1 class="t-titleXl mt4">${TITLE}</h1><p class="t-bodyMd muted mt2" style="margin-bottom:20px">${sub}</p>${body}</div>
      ${st === "error" ? `<div class="snack" role="status"><span class="t-labelMd grow">İnternet bağlantısı yoxdur</span><button class="btn ghost sm" data-go="saving">Yenidən cəhd et</button></div>` : ""}
      <div class="bottombar">${footExtra}<button class="btn block${saving ? " loading" : ""}" ${n ? "" : "disabled"} data-go="saving" aria-label="${n ? "Saxla və davam et" : label}">${label}</button>
      <button class="btn ghost block mt1" style="color:var(--text-secondary)" ${saving ? "disabled" : ""}>Keç</button></div>`;
  }

  const blobs = (i) => [[52, -14, -10], [28, 70, 60], [18, 8, 62]].map(([s, x, y], k) => `<i style="width:${s}px;height:${s}px;left:${(x + i * 7 * (k + 1)) % 120}px;top:${y}px"></i>`).join("");

  function body(sel, st) {
    const dis = st === "saving" ? "disabled" : "";
    const on = (c) => sel.includes(c);
    if (V === "A") return `<div class="cards">${SEC.map(([c, az], i) => `<button class="card-s${on(c) ? " on" : ""}" aria-pressed="${on(c)}" data-sec="${c}" ${dis}>
        <span class="art" aria-hidden="true">${blobs(i)}${glyph(c)}</span><span class="badge" aria-hidden="true">${on(c) ? ic("check") : ""}</span>
        <span class="lbl t-labelLg">${az}</span></button>`).join("")}</div>`;
    if (V === "B") return `<div class="ctiles">${SEC.map(([c, az, , , l, f, d]) => `<button class="ctile${on(c) ? " on" : ""}" style="--hl:${l};--hf:${f};--hd:${d}" aria-pressed="${on(c)}" data-sec="${c}" ${dis}>
        ${glyph(c)}<span class="tick" aria-hidden="true">${on(c) ? ic("check") : ""}</span><span class="t-labelLg">${az}</span></button>`).join("")}</div>`;
    // C
    const tags = sel.length ? SEC.filter(([c]) => on(c)).map(([c, az]) => `<span class="tag t-labelSmStrong">${glyph(c)}${az}</span>`).join("")
      : `<span class="t-bodyMd ph">İxtisas seçin — burada görünəcək</span>`;
    return `<div class="preview" aria-live="polite" aria-label="Online qeyd səhifənizin önbaxışı">
        <span class="url t-caption">${ic("lock")}sheasy.az/sizin-adiniz</span>
        <div class="who"><span class="av" aria-hidden="true">${ic("user")}</span><div class="grow"><div class="t-titleMd">Sizin səhifəniz</div><div class="tags">${tags}</div></div></div></div>
      <div class="row between mt5" style="margin-bottom:12px"><span class="t-labelLg">Sahələr</span><span class="t-caption muted counter">${sel.length ? `${sel.length} seçilib` : "Çoxlu seçim"}</span></div>
      <div class="ichips">${SEC.map(([c, az]) => `<button class="ichip t-labelLg${on(c) ? " on" : ""}" aria-pressed="${on(c)}" data-sec="${c}" ${dis}>${glyph(c)}${az}</button>`).join("")}</div>`;
  }

  // current screen (as implemented in sector_step.dart) for side-by-side comparison
  function now(sel) {
    const tiles = SEC.map(([c, az]) => `<button class="tile${sel.includes(c) ? " on" : ""}" aria-pressed="${sel.includes(c)}" data-sec="${c}"><span class="t-labelLg grow">${az}</span><span class="tick" aria-hidden="true">${sel.includes(c) ? ic("check") : ""}</span></button>`).join("");
    return `${sb()}<div class="scroll no-nav" style="padding-bottom:180px"><div class="onb-bar"><span style="width:44px"></span>${progress}<span style="width:44px"></span></div>
      <h1 class="t-titleXl mt4">${TITLE}</h1><p class="t-bodyMd muted mt2" style="margin-bottom:24px">${SUB.A}</p><div class="tiles">${tiles}</div></div>
      <div class="bottombar"><button class="btn block" ${sel.length ? "" : "disabled"}>Saxla və davam et</button><button class="btn ghost block mt1" style="color:var(--text-secondary)">Keç</button></div>`;
  }

  const sel = (S, key, st) => { if (S.key !== key + st) { S.key = key + st; S.sel = PRESET[st].slice(); } return S.sel; };
  const bind = (el, st, S, ctx) => el.querySelectorAll("[data-sec]").forEach((b) => b.addEventListener("click", () => {
    const c = b.dataset.sec; S.sel = S.sel.includes(c) ? S.sel.filter((x) => x !== c) : [...S.sel, c]; ctx.rerender(); }));

  const COPY = [
    ["İxtisasınız nədir?", "Ваша специализация?", "Your specialization?"],
    [SUB[V], V === "C" ? "Выберите сколько нужно. Клиенты увидят это на вашей странице" : "Выберите сферы, в которых работаете. Они будут на странице онлайн-записи",
      V === "C" ? "Pick as many as you need. Clients will see this on your page" : "Choose the areas you work in. They will appear on your booking page"],
    ...(V === "C" ? [["sheasy.az/sizin-adiniz · Sizin səhifəniz", "sheasy.az/ваше-имя · Ваша страница", "sheasy.az/your-name · Your page"],
      ["İxtisas seçin — burada görünəcək", "Выберите специализацию — она появится здесь", "Pick a specialization — it will show here"],
      ["Sahələr · Çoxlu seçim · 2 seçilib", "Сферы · Можно несколько · Выбрано: 2", "Areas · Multiple choice · 2 selected"]] : []),
    ["Davam et · 2 seçilib", "Продолжить · выбрано 2", "Continue · 2 selected"],
    ["Ən azı birini seçin (disabled)", "Выберите хотя бы одну", "Pick at least one"],
    ["Keç", "Пропустить", "Skip"],
    ["İnternet bağlantısı yoxdur · Yenidən cəhd et", "Нет подключения к интернету · Повторить", "No internet connection · Try again"],
    ...SEC.map((s) => [s[1], s[2], s[3]]),
  ];
  const NOTE = {
    A: "Вариант A: крупные карточки с иллюстрацией. Иллюстрация = фирменная плашка + линейный пиктограм; при выборе плашка заливается градиентом бренда, пиктограм «поворачивается» (scale 1.12, −6°). 5 рядов — экран прокручивается.",
    B: "Вариант B: цветные плитки, у каждой сферы свой оттенок. При выборе плитка заливается цветом, иконка и галочка «подпрыгивают» (pop 350 мс), по углу расходится круг. При «уменьшить движение» — без анимации. Оттенки — вне бренд-палитры (вопрос в README).",
    C: "Вариант C (рекомендую): сверху живое превью страницы онлайн-записи мастера — выбранные сферы сразу появляются там тегами. Снизу — чипы с иконками; на iPhone 14 почти все 10 видны сразу, последний ряд — после короткой прокрутки. Объясняет, зачем шаг, и даёт мгновенный отклик.",
  };
  const S = [["empty", "Ничего не выбрано (default)"], ["some", "Выбрано 2"], ["many", "Выбрано 5, вкл. «Digər»"], ["saving", "Сохранение"], ["error", "Нет сети (snackbar)"]];
  Proto.start({
    kind: "mobile", defaultTheme: "dark",
    title: `FB-03 · İxtisasınız nədir? · вариант ${V}`,
    intro: "Онбординг, шаг 1/3. Мультивыбор. Тапайте по сферам — выбор переключается. Кнопка показывает, сколько выбрано. Второй экран — текущая версия для сравнения.",
    screens: [
      { id: "sector", name: `Вариант ${V}`, task: "FB-03", states: S, copy: COPY, note: NOTE[V],
        render: (st, Sx) => shell(body(sel(Sx, "v", st), st), Sx.sel, st, SUB[V]), bind },
      { id: "now", name: "Сейчас (sector_step.dart)", task: "для сравнения", states: [["now", "Как в приложении"]],
        render: (st, Sx) => now(sel(Sx, "n", st)), bind },
    ],
  });
})();
