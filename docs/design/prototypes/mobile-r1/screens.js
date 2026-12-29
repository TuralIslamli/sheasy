/* Mobile R1 prototype: UI-21 … UI-30 (except schedule — see ../schedule/). One variant per screen (changes to the existing flow, D-19).
   Mock data only. «Today» = Sunday 29.11.2026 for lists; detail examples use 1 December. */
(function () {
  "use strict";
  const { ic, money, dur, appbar, field, sw, sheet, dialog, toast, sk, wheel, errorBlock, esc, initials } = Proto;
  const chev = () => ic("right").replace("<svg", '<svg class="chev"');

  // ---------- mock data ----------
  const SECTORS = ["Manikür / Pedikür", "Saç kəsmə / Düzəltmə", "Saç boyama", "Kirpik / Qaş", "Kosmetologiya", "Masaj / SPA", "Makiyaj / Vizaj", "Bərbər", "Döymə / Piersinq", "Digər"];
  const SERVICES = [
    { n: "Manikür", d: 45, p: 30, on: true }, { n: "Gel-lak örtük", d: 60, p: 40, on: true }, { n: "Manikür + gel-lak", d: 90, p: 60, on: true },
    { n: "Pedikür", d: 60, p: 45, on: true }, { n: "Kirpik artırma (klassik)", d: 120, p: 70.5, on: true }, { n: "Dırnaq dizaynı (1 dırnaq)", d: 15, p: 5, on: false },
  ];
  const CLIENTS = [
    { n: "Leyla Məmmədova", ph: "+994 50 000-00-01", v: 8, last: "26 noyabr" },
    { n: "Könül Rəhimova", ph: "+994 50 000-00-02", v: 5, last: "24 noyabr" },
    { n: "Nərgiz Əliyeva", ph: "+994 50 000-00-03", v: 12, last: "21 noyabr" },
    { n: "Səbinə Quliyeva", ph: "+994 50 000-00-04", v: 1, last: "14 noyabr" },
    { n: "Aysel Hüseynova", ph: "", v: 0, last: "" },
    { n: "Günay Rzayeva", ph: "+994 50 000-00-05", v: 3, last: "2 noyabr" },
    { n: "Leyli Kərimova", ph: "+994 50 000-00-06", v: 2, last: "28 oktyabr" },
  ];
  const TODAY_APPTS = [
    { c: "Könül Rəhimova", s: "Manikür + gel-lak", t: "14:00 – 15:30", p: 60, online: false },
    { c: "Leyla Məmmədova", s: "Manikür", t: "16:00 – 16:45", p: 30, online: true },
    { c: "Aysel Hüseynova", s: "Pedikür", t: "17:30 – 18:30", p: 45, online: false, noPhone: true },
  ];
  const sb = Proto.statusbar;
  // UI-32: a quick-action tap must not open the detail (rule 7); links are mocks, do not navigate
  document.addEventListener("click", (e) => { if (e.target.closest && e.target.closest("[data-stop]")) { e.preventDefault(); e.stopPropagation(); } }, true);

  // ---------- auth shell (Figma auth flow; brand gradient only, D-26) ----------
  const dots = (n, cur) => `<span class="dots" aria-label="Addım ${cur} / ${n}">${Array.from({ length: n }, (_, i) => `<i class="${i + 1 < cur ? "done" : i + 1 === cur ? "cur" : ""}"></i>`).join("")}</span>`;
  const authHead = (o) => `<div class="auth-head"><span class="circle" style="width:180px;height:180px;right:-50px;top:-40px"></span><span class="circle" style="width:110px;height:110px;left:-40px;bottom:-50px"></span>
    <div class="bar">${o.back === false ? "<span style='width:44px'></span>" : `<button class="iconbtn" aria-label="Geri">${ic("left")}</button>`}${o.dots || ""}<span style="width:44px"></span></div>
    <div class="plate">${ic(o.icon)}</div><h1 class="t-titleXl">${o.title}</h1></div>`;
  const authScreen = (o, body, foot) => `${authHead(o)}<div class="scroll no-nav" style="top:${o.top || 250}px;padding:0"><div class="auth-body">${o.sub ? `<p class="t-bodyMd muted" style="margin-bottom:20px">${o.sub}</p>` : ""}${body}</div></div>
    <div class="bottombar plain">${foot}</div>`;
  const statusOver = () => `<div style="position:absolute;top:0;left:0;right:0;z-index:7">${sb()}</div>`;

  // ---------- UI-21 password ----------
  const STRENGTH = { weak: ["Zəif", 1, "error"], fair: ["Orta", 2, "warning"], good: ["Yaxşı", 3, "accent"], strong: ["Güclü", 4, "success"] };
  function pwBlock(o) {
    const st = o.strength && STRENGTH[o.strength];
    const col = st ? (st[2] === "accent" ? "var(--text-accent)" : `var(--status-${st[2]})`) : "";
    const rule = (ok, t, bad) => `<span class="${ok ? "met" : bad ? "bad" : ""} t-labelSm">${ic(ok ? "checkCircle" : bad ? "alert" : "info")}${t}</span>`;
    return `${field({ label: o.label || "Yeni şifrə", value: o.pw ? "•".repeat(o.pw) : "", placeholder: "••••••••", state: o.err ? "err" : o.pw ? "focus" : "", end: `<button class="iconbtn" aria-label="Şifrəni göstər" style="margin-right:-12px">${ic("eye")}</button>`, error: o.err })}
      ${o.pw ? `<div class="strength" aria-hidden="true">${[1, 2, 3, 4].map((i) => `<i style="${st && i <= st[1] ? `background:${col}` : ""}"></i>`).join("")}</div><div class="t-labelSm mt1" style="color:${col}">${st ? st[0] : ""}</div>` : ""}
      <div class="rules">${rule(o.r1, "Ən azı 8 simvol")}${rule(o.r2, "Ən azı 1 hərf")}${rule(o.r3, "Ən azı 1 rəqəm", o.r3bad)}</div>
      ${o.confirm !== false ? `<div class="mt5">${field({ label: "Şifrəni təsdiqləyin", value: o.cf ? "•".repeat(o.cf) : "", placeholder: "••••••••", state: o.match === true ? "ok" : o.match === false ? "err" : "",
        end: o.match === true ? `<span class="success">${ic("check")}</span>` : o.match === false ? `<span class="error-t">${ic("x")}</span>` : "", error: o.match === false ? "Şifrələr uyğun gəlmir" : "" })}</div>` : ""}`;
  }
  const legalLine = `<p class="t-bodySm muted" style="text-align:center;margin-bottom:12px">Davam etməklə <a href="#" class="linkbtn">İstifadə şərtləri</a> və <a href="#" class="linkbtn">Məxfilik siyasəti</a> ilə razılaşırsınız</p>`;
  function password(st, S, c, reset) {
    const cfg = {
      empty: {}, weak: { pw: 8, strength: "weak", r1: 1, r2: 1, r3: 0, r3bad: 1 }, fair: { pw: 8, strength: "fair", r1: 1, r2: 1, r3: 1 },
      strong: { pw: 12, strength: "strong", r1: 1, r2: 1, r3: 1, cf: 12, match: true }, mismatch: { pw: 12, strength: "strong", r1: 1, r2: 1, r3: 1, cf: 11, match: false },
      phone: { pw: 10, strength: "fair", r1: 1, r2: 1, r3: 1, err: "Şifrədə telefon nömrəniz olmamalıdır" },
      long: { pw: 41, strength: "strong", r1: 1, r2: 1, r3: 1, err: "Şifrə çox uzundur. Daha qısa şifrə seçin" },
      common: { pw: 9, strength: "fair", r1: 1, r2: 1, r3: 1, cf: 9, match: true, err: "Bu şifrə çox sadədir. Başqa şifrə seçin" },
      legal: { pw: 12, strength: "strong", r1: 1, r2: 1, r3: 1, cf: 12, match: true }, loading: { pw: 12, strength: "strong", r1: 1, r2: 1, r3: 1, cf: 12, match: true },
    }[st] || {};
    const ok = ["strong", "legal", "loading", "common"].includes(st) && st !== "common";
    const body = (st === "legal" ? `<div class="banner mt0" style="margin-bottom:16px">${ic("info")}<span class="t-bodySm">Şərtlər yeniləndi. Zəhmət olmasa yenidən baxın</span></div>` : "") + pwBlock(cfg);
    const foot = (reset ? "" : legalLine) + `<button class="btn block${st === "loading" ? " loading" : ""}" ${ok ? "" : "disabled"}>${reset ? "Şifrəni yenilə" : "Davam et"} ${ic("right").replace("<svg", '<svg style="transform:rotate(0)"')}</button>`;
    return statusOver() + authScreen({ title: reset ? "Yeni şifrə yaradın" : "Şifrə yaradın", icon: "lock", dots: reset ? dots(3, 3) : dots(6, 3), top: 250 }, body, foot);
  }

  function forgot(st) {
    if (st === "newpass") return password("strong", null, null, true);
    if (st === "otp") return statusOver() + authScreen({ title: "Nömrəni təsdiq edin", icon: "message", dots: dots(3, 2), sub: "+994 50 000-00-07 nömrəsinə göndərilən 6 rəqəmli kodu daxil edin" },
      `<div class="row" style="gap:8px;justify-content:space-between">${[4, 7, 1, "", "", ""].map((d, i) => `<div class="input" style="width:48px;padding:0;justify-content:center;${i === 3 ? "border-color:var(--border-focus);box-shadow:0 0 0 1px var(--border-focus)" : ""}"><span class="t-titleLg">${d}</span></div>`).join("")}</div>
       <p class="t-bodySm muted mt4" style="text-align:center">Kodu yenidən göndər: 0:42</p>`, `<button class="btn block" disabled>Davam et</button>`);
    return statusOver() + authScreen({ title: "Şifrəni bərpa edin", icon: "lock", dots: dots(3, 1), sub: "Qeydiyyatdan keçdiyiniz nömrəni daxil edin — SMS ilə kod göndərəcəyik" },
      field({ label: "Telefon nömrəsi", prefix: "+994", value: "50 123-45-67", state: "focus" }), `<button class="btn block">Kodu göndər</button>`);
  }
  function login(st) {
    const err = st === "invalid" ? "Nömrə və ya şifrə yanlışdır" : st === "locked" ? "Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin" : "";
    return statusOver() + authScreen({ title: "Şifrənizi daxil edin", icon: "lock", dots: dots(2, 2), sub: "+994 50 000-00-07" },
      field({ label: "Şifrə", value: st === "default" ? "" : "••••••••••", placeholder: "••••••••", state: err ? "err" : "", error: err, end: `<button class="iconbtn" aria-label="Şifrəni göstər" style="margin-right:-12px">${ic("eye")}</button>`, disabled: st === "locked" })
      + `<button class="btn ghost mt3" style="padding-left:0" data-go="forgot:phone">Şifrəni unutmusunuz?</button>` + (st === "locked" ? `<p class="t-caption muted mt1">Şifrəni SMS kodu ilə bərpa etsəniz, kilid dərhal açılır.</p>` : ""),
      `<button class="btn block" ${st === "locked" ? "disabled" : ""}>Daxil ol</button>`);
  }

  // ---------- UI-22 onboarding (D-91: calm shell of A2-sign-in, no gradient header; 3-dot progress sector → name → hours) ----------
  const progress = (cur) => `<span class="progress3" role="img" aria-label="Addım ${cur} / 3">${[1, 2, 3].map((i) => `<i class="${i < cur ? "done" : i === cur ? "cur" : ""}"></i>`).join("")}</span>`;
  const onbShell = (o, body, foot) => `${sb()}<div class="scroll no-nav" style="padding-bottom:${o.footH || 170}px">
    <div class="onb-bar">${o.back ? `<button class="iconbtn" aria-label="Geri" data-go="${o.back}">${ic("left")}</button>` : '<span style="width:44px"></span>'}${progress(o.step)}<span style="width:44px"></span></div>
    <h1 class="t-titleXl mt4">${o.title}</h1><p class="t-bodyMd muted mt2" style="margin-bottom:24px">${o.sub}</p>${body}</div>
    <div class="bottombar">${foot}</div>`;
  const skipBtn = (to) => `<button class="btn ghost block mt1" style="color:var(--text-secondary)" data-go="${to}">Keç</button>`;

  function sector(st) {
    const sel = { none: [], some: [0, 3], saving: [0, 3] }[st] || [];
    const tiles = SECTORS.map((s, i) => { const on = sel.includes(i);
      return `<button class="tile${on ? " on" : ""}" aria-pressed="${on}" ${st === "saving" ? "disabled" : ""}><span class="t-labelLg grow">${s}</span><span class="tick" aria-hidden="true">${on ? ic("check") : ""}</span></button>`; }).join("");
    return onbShell({ step: 1, title: "İxtisasınız nədir?", sub: "İşlədiyiniz sahələri seçin. Online qeyd səhifənizdə göstəriləcək" }, `<div class="tiles">${tiles}</div>`,
      `<button class="btn block${st === "saving" ? " loading" : ""}" ${sel.length ? "" : "disabled"} data-go="onbname:empty">Saxla və davam et</button>${skipBtn("onbname:empty")}`);
  }

  function onbName(st) {
    const name = { empty: "", prefilled: "Aynur Məmmədova", name_error: "A" }[st] ?? "Aynur";
    const phone = { phone_typing: "50 123-45", phone_incomplete: "50 123-45", phone_server: "00 000-00-00", empty: "", prefilled: "", name_error: "" }[st] ?? "50 123-45-67";
    const nameErr = st === "name_error" ? "Ad 2–60 hərfdən ibarət olmalıdır" : "";
    const phoneErr = st === "phone_incomplete" ? "Nömrə 9 rəqəmdən ibarət olmalıdır" : st === "phone_server" ? "Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin" : "";
    const ok = !nameErr && !phoneErr && st !== "phone_typing" && (name || phone);
    const body = field({ label: "Ad və soyad", value: name, placeholder: "Məs.: Aynur Məmmədova", state: nameErr ? "err" : st === "prefilled" ? "focus" : "", error: nameErr, help: "Müştərilər sizi bu adla görəcək", disabled: st === "saving" })
      + field({ cls: "mt5", label: "Telefon nömrəniz", prefix: "+994", value: phone, placeholder: "50 123-45-67", attrs: 'type="tel" inputmode="numeric" autocomplete="tel-national"',
        state: phoneErr ? "err" : st === "phone_typing" ? "focus" : st === "filled" ? "ok" : "", error: phoneErr, help: "Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək", disabled: st === "saving",
        end: st === "filled" ? `<span class="success">${ic("check")}</span>` : "" });
    return onbShell({ step: 2, back: "sector:some", title: "Adınız", sub: "Online qeyd səhifənizdə və salamlamada göstərilir" }, body,
      `<button class="btn block${st === "saving" ? " loading" : ""}" ${ok ? "" : "disabled"} data-go="onbhours:default">Davam et</button>${skipBtn("onbhours:default")}`);
  }

  // UI-22 + FB-12: «Ümumi fasilə» card under the hours (same plate, title and pair as the FB-04 row / sheet in ../schedule/)
  const small = (on) => Proto.P.phone.classList.toggle("small", on); // 360 x 640 Android frame, reset by the router on every render
  function onbHours(st) {
    small(st.startsWith("small"));
    const days = st === "none" ? [] : st === "oneday" ? [4] : [0, 1, 2, 3, 4, 5];
    const err = st === "order", outside = st === "break_outside" || st === "small_error", brOrder = st === "break_order", brOn = st !== "break_off";
    const [s, e] = err ? ["19:00", "10:00"] : outside ? ["14:00", "20:00"] : ["10:00", "19:00"];
    const [bs, be] = brOrder ? ["14:00", "13:00"] : ["13:00", "14:00"];
    const fieldT = (l, v, active, bad) => `<button class="input select" style="flex:1;${active ? "border-color:var(--border-focus);box-shadow:0 0 0 1px var(--border-focus)" : bad ? "border-color:var(--status-error);box-shadow:0 0 0 1px var(--status-error)" : ""}" aria-label="${l} ${v}"><span class="col raisedctx"><span class="t-caption muted">${l}</span><span class="t-titleSm">${v}</span></span></button>`;
    const errmsg = (t) => `<div class="errmsg t-labelSm" role="alert">${ic("alert")}<span>${t}</span></div>`;
    const brErr = outside ? "Fasilə iş saatlarının içində olmalıdır" : brOrder ? "Fasilənin başlama vaxtı bitmə vaxtından əvvəl olmalıdır" : "";
    const breakCard = `<div class="card mt5" id="onb-break" style="padding-top:var(--space-2);padding-bottom:var(--space-${brOn ? 3 : 2})">
      <button class="switchrow" role="switch" aria-checked="${brOn}" ${st === "saving" ? "disabled" : ""} data-go="${brOn ? "break_off" : "default"}"><span class="plate">${ic("coffee")}</span><span class="t-labelLg grow">Ümumi fasilə</span><span class="switch${brOn ? " on" : ""}"></span></button>
      ${brOn ? `<div class="row mt2" style="gap:8px">${fieldT("Başlama", bs, st === "break_picker", outside)}<span class="muted">–</span>${fieldT("Bitmə", be, false, brOrder)}</div>
      ${brErr ? errmsg(brErr) : `<p class="help t-caption">Bütün iş günlərinə tətbiq olunur. Bu vaxt online qeyd bağlıdır</p>`}
      ${st === "break_picker" ? wheel("13", "00") : ""}` : ""}</div>`;
    const body = `<label class="label t-labelSm">İş günləri</label>
      <div class="row" style="gap:${st.startsWith("small") ? 2 : 6}px;justify-content:space-between">${Proto.WD.map((w, i) => `<button class="chip t-labelLg${days.includes(i) ? " on" : ""}" style="padding:0;width:44px" aria-pressed="${days.includes(i)}" aria-label="${Proto.WDF[i]}">${w}</button>`).join("")}</div>
      ${st === "none" ? errmsg("Ən azı 1 iş günü seçin") : ""}
      <label class="label t-labelSm mt5">Saatlar</label>
      <div class="row" style="gap:8px">${fieldT("Başlama", s, false, false)}<span class="muted">–</span>${fieldT("Bitmə", e, st === "picker", err)}</div>
      ${err ? errmsg("Başlama vaxtı bitmə vaxtından əvvəl olmalıdır") : ""}
      ${st === "picker" ? wheel("19", "00") : ""}
      ${breakCard}
      <div class="banner info mt5">${ic("info")}<span class="t-bodySm">İstirahət günlərini və ayrı günlər üçün fasiləni sonra <b>Ayarlar → İş qrafiki</b> bölməsində dəyişə bilərsiniz.</span></div>`;
    return onbShell({ step: 3, back: "onbname:filled", title: "İş saatları", sub: "Müştərilər yalnız bu saatlarda online qeyd edə biləcək" }, body,
      `<button class="btn block${st === "saving" ? " loading" : ""}" ${err || brErr || st === "none" ? "disabled" : ""} data-go="welcome:named">Saxla</button>${skipBtn("welcome:named")}`);
  }
  // FB-12: a new break error or an opened break wheel is scrolled fully above the bottom bar (Scrollable.ensureVisible in Flutter)
  const bindHours = (el, st) => { if (!["break_picker", "small_error"].includes(st)) return;
    const c = el.querySelector("#onb-break"), sc = el.querySelector(".scroll"), bar = el.querySelector(".bottombar");
    sc.scrollTop += Math.max(0, c.getBoundingClientRect().bottom + 12 - bar.getBoundingClientRect().top); };

  const twoAnchors = (size) => `<svg class="logo" width="${size}" height="${size}" viewBox="0 0 1024 1024" role="img" aria-label="Sheasy" style="stroke:none">
    <defs><linearGradient id="gaw" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1A56DB"/><stop offset="1" stop-color="#3B82F6"/></linearGradient></defs><rect width="1024" height="1024" rx="225" fill="url(#gaw)"/>
    <path d="M 720 320 C 720 240, 280 240, 280 460 C 280 540, 720 540, 720 660 C 720 780, 280 780, 280 700" fill="none" stroke="#FFFFFF" stroke-width="88" stroke-linecap="round" stroke-linejoin="round"/>
    <circle cx="720" cy="320" r="68" fill="#FFFFFF"/><circle cx="280" cy="700" r="68" fill="#FFFFFF"/></svg>`;
  function welcome(st) {
    return `${sb()}<div class="scroll no-nav" style="display:flex;flex-direction:column;justify-content:center;align-items:center;text-align:center;padding-bottom:160px">
      ${twoAnchors(88)}
      <h1 class="t-titleXl mt6">${st === "noname" ? "Xoş gəlmisiniz!" : "Xoş gəlmisiniz, Aynur!"}</h1>
      <p class="t-bodyMd muted mt2" style="max-width:300px">Hesabınız hazırdır. Xidmətlərinizi əlavə edin və online qeyd linkinizi müştərilərlə paylaşın.</p></div>
      <div class="bottombar plain"><button class="btn block${st === "saving" ? " loading" : ""}" data-go="home:new">Başlayaq</button></div>`;
  }

  // ---------- Home R1 (UI-25, D-41: no weekly card, no bell) ----------
  function home(st) {
    const loading = st === "loading", empty = st === "empty" || st === "new";
    const appts = empty ? [] : TODAY_APPTS;
    const greet = `<div class="row" style="min-height:64px;margin-top:4px"><span class="avatar">AM</span><span class="col grow"><span class="t-labelSm muted">Günortanız xeyir,</span><span class="t-titleLg">Aynur M.</span></span>
      <button class="iconbtn raised" aria-label="Tema">${ic("sun")}</button></div>`;
    const share = st === "new" ? `<div class="card mt4" style="background:var(--bg-accentSubtle);border-color:var(--border-default)"><div class="row" style="align-items:flex-start"><span class="plate" style="background:var(--accent-fill);color:var(--text-onAccent)">${ic("link")}</span>
      <span class="col grow"><span class="t-titleSm">Online qeyd linkinizi paylaşın</span><span class="t-bodySm mt1">Müştərilər linklə özləri qeyd olunsun — siz bildiriş alacaqsınız.</span></span></div>
      <div class="row mt3" style="gap:8px"><button class="btn sm" data-go="online:ready">${ic("share")} Paylaş</button><button class="btn ghost" style="color:var(--text-primary)" aria-label="Bağla">Sonra</button></div></div>` : "";
    const tiles = loading ? `<div class="row mt3">${sk(120, "50%", "border-radius:16px")}${sk(120, "50%", "border-radius:16px")}</div>` : `<div class="row mt3" style="align-items:stretch">
      <div class="card grow"><span class="plate">${ic("clipboard")}</span><div class="t-labelSm muted mt3">Qeydlər</div><div class="t-titleXl">${appts.length}</div></div>
      <div class="card grow"><span class="plate ok">${ic("wallet")}</span><div class="t-labelSm muted mt3">Məbləğ</div><div class="t-titleXl">${money(appts.reduce((a, x) => a + x.p, 0))}</div></div></div>`;
    const list = loading ? [0, 1, 2].map(() => sk(84, "100%", "margin-top:12px;border-radius:16px")).join("")
      : appts.length ? appts.map((a) => apptCard(a)).join("")
      : `<div class="card empty" style="padding:28px 24px"><div class="big">${ic("cal")}</div><div class="t-titleMd">Bu gün qeyd yoxdur</div><p class="t-bodySm muted mt2">SHEASY düyməsi ilə qeyd əlavə edin.</p></div>`;
    return `${sb()}<div class="scroll">${greet}${share}<div class="section"><h2 class="t-labelLg muted" style="padding:0 4px">Bu gün</h2>${tiles}</div>
      <div class="section"><h2 class="t-labelLg muted" style="padding:0 4px;margin-bottom:0">Gözləyən qeydlər</h2>${list}</div></div>${Proto.nav("home")}
      ${st === "push" ? `<div class="pushbanner" role="status"><span class="plate" style="width:36px;height:36px;background:var(--gradient-brand);color:var(--text-onAccent)">${ic("bell")}</span>
        <span class="col grow"><span class="t-labelLg">Yeni online qeyd</span><span class="t-bodySm muted">Leyla · Manikür · 1 dek, 12:00</span></span><span class="t-caption muted">indi</span></div>` : ""}`;
  }
  // UI-32 quick actions (D-60, D-102): icon buttons 44 × 44, Lucide phone / message-circle, accent; not rendered without phone
  const quick = (a) => a.noPhone ? "" : `<span class="qa" data-a11y-group><a class="iconbtn qa-btn" href="tel:" aria-label="Zəng et: ${a.c}" data-stop>${ic("phone")}</a><a class="iconbtn qa-btn" href="https://wa.me/" aria-label="Mesaj: ${a.c}" data-stop>${ic("message")}</a></span>`;
  const apptCard = (a, o = {}) => `<div class="card row mt3 apptcard" role="button" tabindex="0" style="width:100%;align-items:flex-start;${o.edge ? "border-left:3px solid var(--text-accent)" : ""}" data-go="appt:${a.noPhone ? "nophone" : a.online ? "online" : "scheduled"}" aria-label="${a.c}, ${a.s}, ${a.t}">
      <span class="avatar">${initials(a.c)}</span><span class="col grow"><span class="row between"><span class="t-titleSm ellipsis">${a.c}</span>${o.price ? `<span class="t-labelLg">${money(a.p)}</span>` : ""}</span>
      <span class="t-bodyMd muted">${a.s}</span><span class="row mt1" style="gap:6px;align-items:center"><span class="row grow" style="gap:6px;flex-wrap:wrap"><span class="t-labelSm accent row" style="gap:4px">${ic("clock").replace("<svg", '<svg style="width:14px;height:14px"')}${a.t}</span>${a.online ? '<span class="pill t-labelSm">' + ic("globe") + " Online</span>" : ""}${o.status || ""}</span>${quick(a)}</span></span></div>`;

  // ---------- Calendar bg + appointment detail (UI-25) ----------
  function calendarBg() {
    const days = [30, 1, 2, 3, 4, 5, 6];
    return `${sb()}<div class="scroll"><div style="height:8px"></div><div class="card" style="padding:16px 12px 4px"><div class="t-labelLg" style="padding:0 4px">Dekabr 2026</div>
      <div class="mgrid mt3">${Proto.WD.map((w, i) => `<span class="wd t-micro" style="${i > 4 ? "color:var(--status-error)" : ""}">${w}</span>`).join("")}${days.map((d) => `<span class="d"><span class="t-labelMd" style="${d === 1 ? "background:var(--accent-fill);color:var(--text-onAccent)" : ""}">${d}</span></span>`).join("")}</div>
      <button class="btn ghost block t-labelSm" style="color:var(--text-secondary)">${ic("down")} Ayı göstər</button></div>
      <div class="row between mt5" style="padding:0 4px"><span class="col"><span class="t-labelLg">1 dekabr</span><span class="t-caption muted">Çərşənbə axşamı · 3 qeyd · 135 ₼</span></span><button class="btn sm">${ic("plus")} Qeyd</button></div>
      ${[{ c: "Leyla Məmmədova", s: "Manikür", t: "12:00 – 12:45", p: 30, online: true }, { c: "Könül Rəhimova", s: "Manikür + gel-lak", t: "14:00 – 15:30", p: 60 }, { c: "Aysel Hüseynova", s: "Pedikür", t: "17:30 – 18:30", p: 45, noPhone: true }]
        .map((a) => apptCard(a, { price: true, edge: true, status: '<span class="pill t-labelSm">Gözlənilir</span>' })).join("")}</div>${Proto.nav("cal")}`;
  }
  const STATUS_PILL = { scheduled: ["Gözlənilir", ""], completed: ["Tamamlandı", "ok"], cancelled: ["Ləğv edildi", "err"], no_show: ["Gəlmədi", "warn"] };
  function appt(st) {
    const online = ["online", "started", "cancelled_online", "cancel_hint"].includes(st);
    const noPhone = st === "nophone";
    const status = st === "completed" ? "completed" : st === "no_show" ? "no_show" : ["cancelled", "cancelled_online", "cancel_hint"].includes(st) ? "cancelled" : "scheduled";
    const started = ["started", "completed", "no_show"].includes(st);
    const a = online ? { c: "Leyla Məmmədova", ph: "+994 50 000-00-01", s: "Manikür", d: started ? "29 noyabr, bazar" : "1 dekabr, çərşənbə axşamı", t: "12:00 – 12:45", m: 45, p: 30, note: "" }
      : { c: "Könül Rəhimova", ph: "+994 50 000-00-02", s: "Manikür + gel-lak", d: started ? "29 noyabr, bazar" : "1 dekabr, çərşənbə axşamı", t: "14:00 – 15:30", m: 90, p: 60, note: "Açıq çəhrayı rəng istəyir" };
    if (noPhone) { a.c = "Aysel Hüseynova"; a.ph = ""; a.s = "Pedikür"; a.t = "17:30 – 18:30"; a.m = 60; a.p = 45; a.note = ""; }
    const [pl, pc] = STATUS_PILL[status];
    const row = (k, v) => `<div class="row between" style="min-height:44px;border-bottom:1px solid var(--border-default)"><span class="t-bodyMd muted">${k}</span><span class="t-labelLg" style="text-align:right">${v}</span></div>`;
    let acts = "";
    if (status === "scheduled") acts = `${started ? `<div class="row" style="gap:8px"><button class="btn sm grow" style="background:var(--statusFill-success);color:var(--statusFill-onFill)">${ic("check")} Tamamlandı</button><button class="btn sm secondary grow">Gəlmədi</button></div>` : ""}
      <div class="row ${started ? "mt2" : ""}" style="gap:8px"><button class="btn sm secondary grow" data-go="form:edit">${ic("edit")} Redaktə et</button><button class="btn sm outline grow" style="color:var(--status-error)" data-go="cancel_confirm">Ləğv et</button></div>`;
    else if (status === "completed") acts = `<div class="row" style="gap:8px"><button class="btn sm secondary grow">Gözlənilir et</button><button class="btn sm secondary grow">Gəlmədi</button></div>`;
    else if (status === "no_show") acts = `<div class="row" style="gap:8px"><button class="btn sm secondary grow">Gözlənilir et</button><button class="btn sm secondary grow">Tamamlandı</button></div>`;
    const contact = noPhone ? "" : `<div class="row mt3" style="gap:8px"><a class="btn sm secondary grow" href="tel:" aria-label="Zəng et: ${a.c}" data-stop>${ic("phone")} Zəng et</a><a class="btn sm secondary grow" href="https://wa.me/" aria-label="Mesaj: ${a.c}" data-stop>${ic("message")} Mesaj</a></div>`;
    const body = `<div class="row"><span class="avatar">${initials(a.c)}</span><span class="col grow"><span class="t-titleMd">${a.c}</span>${a.ph ? `<span class="t-bodySm muted">${a.ph}</span>` : ""}</span></div>${contact}
      <div class="row mt3" style="gap:6px"><span class="pill ${pc} t-labelSm">${pl}</span>${online ? `<span class="pill t-labelSm">${ic("globe")} Online</span>` : ""}</div>
      ${online ? `<p class="t-bodySm muted mt2">Online adı: Leyla M.</p>` : ""}
      <div class="mt3">${row("Xidmət", a.s)}${row("Tarix", a.d)}${row("Vaxt", a.t)}${row("Müddət", dur(a.m))}${row("Qiymət", money(a.p))}${a.note ? row("Qeyd", a.note) : ""}</div>
      ${st === "cancel_hint" ? `<div class="banner mt4">${ic("info")}<span class="col grow"><span class="t-bodySm">Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir</span>
        <span class="t-labelSmStrong accent mt2">Zəng et</span></span></div>` : ""}`;
    return calendarBg() + sheet("Qeyd", body, acts) +
      (st === "cancel_confirm" ? dialog("Qeyd ləğv edilsin?", "Vaxt online qeyd üçün dərhal boşalacaq.", `<button class="btn danger block" data-go="cancel_hint">Ləğv et</button><button class="btn secondary block" data-go="online">Geri</button>`) : "");
  }

  // ---------- UI-26 appointment form ----------
  function form(st) {
    const edit = st === "edit";
    const newClient = st === "newclient";
    const searching = st === "search";
    const filled = ["filled", "overlap", "edit", "saving", "custom"].includes(st);
    const custom = st === "custom";
    const missing = st === "validation";
    const clientField = searching ? `${field({ label: "Müştəri", value: "ley", state: "focus", end: ic("search") })}
        <div class="card flush mt1">${CLIENTS.filter((x) => /ley/i.test(x.n)).map((x) => `<button class="li"><span class="avatar sm">${initials(x.n)}</span><span class="col grow"><span class="t-labelLg">${x.n}</span><span class="t-caption muted">${x.ph}</span></span></button>`).join("")}
        <button class="li accent">${ic("plus")}<span class="t-labelLg">Yeni müştəri: «ley»</span></button></div>`
      : newClient ? `<label class="label t-labelSm">Müştəri</label><div class="card" style="padding:12px"><div class="row between"><span class="t-labelLg">Yeni müştəri</span><button class="btn ghost" style="padding:0 4px">Mövcuddan seç</button></div>
        ${field({ label: "", value: "Aysel", placeholder: "Ad", aria: "Müştərinin adı", cls: "mt2" })}${field({ label: "", prefix: "+994", value: "", placeholder: "Telefon (istəyə görə)", aria: "Telefon", cls: "mt2" })}</div>`
      : filled ? `<label class="label t-labelSm">Müştəri</label><div class="input select" role="button" tabindex="0"><span class="row grow"><span class="avatar sm">LM</span><span class="col"><span class="t-labelLg">Leyla Məmmədova</span><span class="t-caption muted">+994 50 000-00-01</span></span></span>${ic("x")}</div>`
      : field({ label: "Müştəri", placeholder: "Ad və ya nömrə ilə axtarın", state: missing ? "err" : "", error: missing ? "Müştəri seçin" : "", end: ic("search") });
    const svc = `<label class="label t-labelSm mt5">Xidmət</label><div class="chips">${SERVICES.filter((s) => s.on).slice(0, 4).map((s, i) => `<button class="chip t-labelMd${filled && !custom && i === 0 ? " on" : ""}" aria-pressed="${filled && !custom && i === 0}">${s.n}</button>`).join("")}
      <button class="chip t-labelMd${custom ? " on" : ""}">${ic("plus")} Başqa xidmət</button></div>
      ${custom ? field({ label: "", value: "Dırnaq bərpası", placeholder: "Xidmətin adı", aria: "Xidmətin adı", cls: "mt2", state: "focus" }) : ""}
      ${missing ? `<div class="errmsg t-labelSm">${ic("alert")}<span>Xidmət seçin və ya adını yazın</span></div>` : ""}`;
    const two = (a, b) => `<div class="row mt4" style="gap:12px;align-items:flex-start">${a}${b}</div>`;
    const sel = (l, v) => field({ label: l, value: v, select: true, cls: "grow", end: ic("down") });
    const body = `${clientField}${svc}
      ${two(sel("Tarix", "1 dek, ç.a."), sel("Vaxt", "12:00"))}
      ${two(sel("Müddət", filled ? "45 dəq" : custom ? "60 dəq" : "—"), field({ label: "Qiymət", value: filled ? "30" : "", placeholder: "0", end: '<span class="t-labelLg">₼</span>', cls: "grow", attrs: 'inputmode="decimal"' }))}
      <div class="mt4"><label class="label t-labelSm">Qeyd</label><div class="input"><textarea class="t-bodyMd" placeholder="Məs.: rəng seçimi, istək" aria-label="Qeyd">${edit ? "Açıq çəhrayı rəng istəyir" : ""}</textarea></div><div class="help t-caption" style="text-align:right">${edit ? 25 : 0}/500</div></div>`;
    const foot = `<button class="btn block${st === "saving" ? " loading" : ""}" ${missing || st === "empty" ? "disabled" : ""} data-go="overlap">Saxla</button>`;
    return calendarBg() + sheet(edit ? "Qeydi redaktə et" : "Yeni qeyd", body, foot, { full: true }) +
      (st === "overlap" ? dialog("Bu vaxtda artıq qeyd var. Yenə də saxlansın?", "12:00 – 12:45 · Səbinə Quliyeva · Manikür", `<button class="btn block">Yenə də saxla</button><button class="btn secondary block" data-go="filled">Geri</button>`) : "");
  }

  // ---------- UI-23 services ----------
  function services(st) {
    const loading = st === "loading", empty = st === "empty", error = st === "error";
    const list = loading ? `<div class="card">${[0, 1, 2, 3].map(() => sk(20, "100%", "margin:12px 0")).join("")}</div>` : error ? errorBlock() : empty
      ? `<div class="card empty"><div class="big">${ic("scissors")}</div><div class="t-titleMd">Hələ xidmət yoxdur</div><p class="t-bodySm muted mt2">Müştərilər online qeyddə bu siyahıdan seçəcək.</p><button class="btn mt5" data-go="new">${ic("plus")} İlk xidməti əlavə edin</button></div>`
      : `<div class="card flush">${SERVICES.map((s) => `<button class="li" data-go="edit" aria-label="${s.n}, ${dur(s.d)}, ${money(s.p)}${s.on ? "" : ", gizli"}"><span class="col grow"><span class="t-labelLg ellipsis" style="${s.on ? "" : "color:var(--text-secondary)"}">${s.n}</span><span class="t-bodySm muted">${dur(s.d)} · ${money(s.p)}</span></span>
          ${s.on ? "" : '<span class="pill neutral t-labelSm">Gizli</span>'}${chev()}</button>`).join("")}</div>
        <button class="btn secondary block mt4" data-go="new">${ic("plus")} Xidmət əlavə et</button>`;
    const base = `${sb()}<div class="scroll no-nav">${appbar("Xidmətlər")}${list}</div>`;
    if (!["new", "edit", "dup", "delete", "saving"].includes(st)) return base;
    const editing = st === "edit" || st === "delete";
    const body = `${field({ label: "Xidmətin adı", value: st === "new" ? "" : st === "dup" ? "Manikür" : "Manikür", placeholder: "Məs.: Manikür", state: st === "dup" ? "err" : "", error: st === "dup" ? "Bu adda xidmət artıq var" : "" })}
      <label class="label t-labelSm mt5">Müddət</label><div class="chips">${[30, 45, 60, 90, 120].map((m) => `<button class="chip t-labelMd${(st === "new" ? 60 : 45) === m ? " on" : ""}">${dur(m)}</button>`).join("")}<button class="chip t-labelMd">Başqa…</button></div>
      ${field({ label: "Qiymət", value: st === "new" ? "" : "30", placeholder: "0", end: '<span class="t-labelLg">₼</span>', cls: "mt5", attrs: 'inputmode="decimal"', help: "0 – 10 000 ₼" })}
      <div class="mt4">${sw(true, "Online qeyddə göstər", "Söndürsəniz, xidmət siyahıda «Gizli» qalır")}</div>
      ${editing ? `<button class="btn ghost danger mt2" style="padding-left:0" data-go="delete">${ic("trash")} Sil</button>` : ""}`;
    return base + sheet(st === "new" ? "Yeni xidmət" : "Xidmət", body, `<button class="btn block${st === "saving" ? " loading" : ""}" ${st === "dup" ? "disabled" : ""}>Saxla</button>`) +
      (st === "delete" ? dialog("Xidmət silinsin? Mövcud qeydlər dəyişməyəcək", "", `<button class="btn danger block" data-go="list">Sil</button><button class="btn secondary block" data-go="edit">Geri</button>`) : "");
  }

  // ---------- UI-27 clients ----------
  function clients(st) {
    const loading = st === "loading";
    const q = st === "search" ? "ley" : st === "nores" ? "Zərifə" : "";
    let list = CLIENTS;
    if (q) list = CLIENTS.filter((x) => x.n.toLowerCase().includes(q.toLowerCase()));
    const body = loading ? `<div class="card">${[0, 1, 2, 3, 4].map(() => `<div class="row" style="margin:12px 0">${sk(48, "48px", "border-radius:50%")}<div class="grow">${sk(16, "60%")}${sk(12, "40%", "margin-top:8px")}</div></div>`).join("")}</div>`
      : st === "error" ? errorBlock()
      : st === "empty" ? `<div class="card empty"><div class="big">${ic("users")}</div><div class="t-titleMd">Hələ müştəri yoxdur</div><p class="t-bodySm muted mt2">Müştərilər qeydlərdən avtomatik əlavə olunur</p></div>`
      : !list.length ? `<div class="empty"><div class="big">${ic("search")}</div><div class="t-titleMd">Heç nə tapılmadı</div></div>`
      : `<div class="card flush">${list.map((x) => `<button class="li" data-go="client:detail" aria-label="${x.n}"><span class="avatar">${initials(x.n)}</span><span class="col grow"><span class="t-labelLg ellipsis">${x.n}</span>
          <span class="t-bodySm muted">${x.ph || "Nömrə yoxdur"}</span><span class="t-caption muted">${x.v ? `${x.v} vizit · son: ${x.last}` : "Hələ vizit yoxdur"}</span></span>${chev()}</button>`).join("")}</div>`;
    return `${sb()}<div class="scroll"><h1 class="screen-title t-titleXl">Müştərilər</h1>
      ${st === "empty" ? "" : field({ placeholder: "Ad və ya nömrə ilə axtarın", aria: "Axtarış", value: q, state: q ? "focus" : "", end: q ? `<button class="iconbtn" aria-label="Təmizlə" style="margin-right:-12px">${ic("x")}</button>` : ic("search") })}
      <div class="mt3">${body}</div></div>${Proto.nav("clients")}`;
  }
  function client(st) {
    const noPhone = st === "nophone";
    const c = noPhone ? { n: "Aysel Hüseynova", ph: "" } : { n: "Leyla Məmmədova", ph: "+994 50 000-00-01" };
    const hist = [["1 dekabr, 12:00", "Manikür", 30, ""], ["26 noyabr, 16:00", "Manikür + gel-lak", 60, "ok"], ["12 noyabr, 11:00", "Manikür", 30, "ok"], ["29 oktyabr, 15:30", "Pedikür", 45, "warn"]];
    const base = `${sb()}<div class="scroll">${appbar("", { right: `<button class="iconbtn" aria-label="Redaktə et" data-go="edit">${ic("edit")}</button>` })}
      <div class="col" style="align-items:center;text-align:center"><span class="avatar lg">${initials(c.n)}</span><h1 class="t-titleXl mt3">${c.n}</h1><span class="t-bodyMd muted">${c.ph || "Nömrə yoxdur"}</span>
        ${c.ph ? `<a class="btn sm mt3" href="tel:">${ic("phone")} Zəng et</a>` : `<button class="btn sm secondary mt3" data-go="edit">${ic("plus")} Nömrə əlavə et</button>`}</div>
      <div class="row mt5" style="align-items:stretch;gap:8px">${(noPhone ? [["Vizit", "0"], ["Ümumi məbləğ", money(0)], ["Növbəti qeyd", "3 dek, 10:00"]] : [["Vizit", "8"], ["Ümumi məbləğ", money(285)], ["Növbəti qeyd", "1 dek, 12:00"]]).map(([k, v]) => `<div class="card grow" style="padding:12px"><div class="t-caption muted">${k}</div><div class="t-labelLg mt1">${v}</div></div>`).join("")}</div>
      <div class="section"><div class="section-head"><h2 class="t-labelLg">Qeydlər</h2><button class="btn ghost" data-go="edit">Redaktə et</button></div><div class="card"><p class="t-bodyMd ${noPhone ? "muted" : ""}">${noPhone ? "Qeyd yoxdur" : "Gel-lak: açıq çalarlar. Cümə günləri gələ bilmir."}</p></div></div>
      <div class="section"><h2 class="t-labelLg" style="padding:0 4px 12px">Tarixçə</h2><div class="card flush">${(noPhone ? hist.slice(0, 1) : hist).map(([d, s, p, k]) => `<button class="li" data-go="appt:scheduled"><span class="col grow"><span class="t-labelLg">${d}</span><span class="t-bodySm muted">${s} · ${money(p)}</span></span>
        <span class="pill ${k} t-labelSm">${k === "ok" ? "Tamamlandı" : k === "warn" ? "Gəlmədi" : "Gözlənilir"}</span></button>`).join("")}</div></div></div>${Proto.nav("clients")}`;
    if (st !== "edit" && st !== "exists") return base;
    return base + sheet("Müştərini redaktə et", `${field({ label: "Ad", value: c.n })}${field({ label: "Telefon", prefix: "+994", value: st === "exists" ? "50 222-14-09" : "55 987-65-43", cls: "mt4", state: st === "exists" ? "err" : "", error: st === "exists" ? "Bu nömrə ilə başqa müştəri var" : "", help: "İstəyə görə" })}
      <div class="mt4"><label class="label t-labelSm">Qeydlər</label><div class="input"><textarea class="t-bodyMd" aria-label="Qeydlər">Gel-lak: açıq çalarlar. Cümə günləri gələ bilmir.</textarea></div><div class="help t-caption" style="text-align:right">50/1000</div></div>`,
      `<button class="btn block" ${st === "exists" ? "disabled" : ""}>Saxla</button>`);
  }

  // ---------- UI-28 online booking ----------
  function online(st) {
    const notReady = st === "notready" || st === "off";
    const pushOff = st === "pushoff";
    const ready = !notReady;
    const link = `<div class="card" style="padding:20px"><div class="row"><span class="plate">${ic("link")}</span><span class="col grow"><span class="t-caption muted">Sizin linkiniz</span><span class="t-titleSm accent" style="word-break:break-all">sheasy.az/aynur-nails</span></span></div>
      <div class="row mt4" style="gap:8px"><button class="btn sm secondary grow" data-go="copied">${ic("copy")} Kopyala</button><button class="btn sm grow">${ic("share")} Paylaş</button></div>
      <p class="t-bodySm muted mt4 row" style="gap:8px;align-items:flex-start">${ic("phone").replace("<svg", '<svg style="width:16px;height:16px;margin-top:2px"')}Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir — ləğv və ya dəyişiklik üçün sizə zəng edəcək</p></div>`;
    const items = [["Ad", "Adınızı yazın", st !== "x", "user"], ["Xidmət", "Ən azı 1 xidmət əlavə edin", false, "scissors"], ["Qrafik", "İş saatlarını təyin edin", false, "clock"], ["Aktiv", "Online qeydi aktiv edin", st !== "off", "zap"]];
    const missing = st === "off" ? [3] : [1, 2];
    const check = `<div class="card flush"><div style="padding:16px 16px 4px" class="t-labelLg">Online qeyd üçün tamamlayın:</div>${items.map(([k, t, , i], idx) => {
      const miss = missing.includes(idx);
      return `<button class="li" ${miss ? "" : 'aria-disabled="true"'}><span class="plate ${miss ? "" : "ok"}">${ic(miss ? i : "check")}</span><span class="grow t-labelLg" style="${miss ? "" : "color:var(--text-secondary)"}">${t}</span>${miss ? chev() : ""}</button>`; }).join("")}</div>
      <p class="t-caption muted mt2" style="padding:0 4px">Hazır olana qədər müştərilər linkdə «Usta hazırda online qeyd qəbul etmir» görür.</p>`;
    const settings = `<div class="section"><div class="card flush">
      <div class="li">${sw(st !== "off", "Online qeyd aktivdir", st === "off" ? "Söndürülüb — link işləyir, amma qeyd qəbul etmir" : "")}</div>
      <button class="li" data-go="buffer"><span class="grow col"><span class="t-labelLg">Qeydlər arasında fasilə</span><span class="t-caption muted">Yalnız online qeydlərə tətbiq olunur</span></span><span class="t-labelLg muted">10 dəq</span>${chev()}</button>
      <button class="li" data-go="slug"><span class="grow t-labelLg">Linki dəyiş</span>${chev()}</button>
      <button class="li"><span class="grow t-labelLg">İş qrafiki</span><span class="t-bodySm muted">Be–Şə</span>${chev()}</button></div></div>`;
    const warn = pushOff ? `<div class="banner mt2" style="margin-bottom:16px">${ic("bellOff")}<span class="col grow"><span class="t-bodySm">Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz</span><button class="btn sm secondary mt2" style="align-self:flex-start">Ayarları aç</button></span></div>` : "";
    const base = `${sb()}<div class="scroll no-nav">${appbar("Online qeyd")}${warn}${ready ? link : check}${settings}</div>`;
    let over = "";
    if (st === "copied") over = toast("Kopyalandı");
    if (st === "buffer") over = sheet("Qeydlər arasında fasilə", `<p class="t-bodySm muted">Online qeydlər arasında hazırlıq üçün boş vaxt. Mövcud qeydlərə təsir etmir.</p>
      <div class="chips mt4">${[0, 5, 10, 15, 20, 30].map((m) => `<button class="chip t-labelLg${m === 10 ? " on" : ""}" style="min-width:96px">${m ? m + " dəq" : "Yoxdur"}</button>`).join("")}</div>`, `<button class="btn block">Saxla</button>`);
    if (st.startsWith("slug")) {
      const k = st.slice(5) || "ok";
      const v = { ok: "aynur-nails-baku", taken: "aynur", invalid: "ay", reserved: "admin", limit: "aynur-nails-baku", saving: "aynur-nails-baku" }[k];
      const msg = { taken: "Bu link artıq tutulub", invalid: "3–30 simvol: latın hərfləri, rəqəmlər, «-»", reserved: "Bu link istifadə edilə bilməz", limit: "Linki 30 gündə 3 dəfədən çox dəyişmək olmaz" }[k];
      over = sheet("Linki dəyiş", `${field({ label: "Link", prefix: "sheasy.az/", value: v, state: msg ? "err" : "ok", error: msg, end: !msg ? `<span class="success" aria-label="Boşdur">${ic("check")}</span>` : "" })}
        ${!msg ? `<div class="help t-caption success">Bu link boşdur</div>` : ""}<p class="t-bodySm muted mt3 row" style="gap:8px">${ic("info").replace("<svg", '<svg style="width:16px;height:16px"')}Köhnə link də işləyəcək</p>`,
        `<button class="btn block${k === "saving" ? " loading" : ""}" ${msg ? "disabled" : ""}>Saxla</button>`);
    }
    if (st === "preprompt") over = sheet("", `<div style="text-align:center;padding:8px 8px 0"><div style="width:72px;height:72px;margin:0 auto;border-radius:24px;background:var(--gradient-brand);display:grid;place-items:center;color:var(--text-onAccent)">${ic("bell").replace("<svg", '<svg style="width:32px;height:32px"')}</div>
        <h2 class="t-titleLg mt4">Yeni online qeydlər haqqında dərhal xəbər tutun</h2><p class="t-bodyMd muted mt2">Müştəri linkinizlə qeyd olunan kimi telefonunuza bildiriş gələcək.</p></div>`,
      `<button class="btn block">İcazə ver</button><button class="btn ghost block mt1" style="color:var(--text-secondary)">Sonra</button>`);
    return base + over;
  }

  // ---------- UI-30 settings ----------
  function settings(st) {
    const grp = (t, rows) => `<div class="section"><h2 class="t-labelSm muted label" style="padding:0 4px">${t}</h2><div class="card flush">${rows}</div></div>`;
    const r = (icon, t, v, go, cls = "") => `<button class="li" ${go ? `data-go="${go}"` : ""}><span class="plate ${cls}" style="width:36px;height:36px">${ic(icon)}</span><span class="grow t-labelLg ${cls === "danger" ? "error-t" : ""}">${t}</span>${v ? `<span class="t-bodySm muted">${v}</span>` : ""}${cls === "danger" ? "" : chev()}</button>`;
    const base = `${sb()}<div class="scroll"><h1 class="screen-title t-titleXl">Ayarlar</h1>
      <button class="card row" style="width:100%" data-go="profile:default"><span class="avatar lg">AM</span><span class="col grow"><span class="t-titleMd">Aynur Məmmədova</span><span class="t-bodySm muted">Manikür / Pedikür · Kirpik / Qaş</span><span class="t-caption muted">+994 50 000-00-07</span></span>${chev()}</button>
      ${grp("Biznes", r("scissors", "Xidmətlər", "5", "services:list") + r("clock", "İş qrafiki", "Be–Şə") + r("link", "Online qeyd", "Aktiv", "online:ready"))}
      ${grp("Tətbiq", r("globe", "Dil", "Azərbaycanca", "lang") + r("palette", "Tema", "Sistem"))}
      ${grp("Hüquqi", r("file", "İstifadə şərtləri") + r("shield", "Məxfilik siyasəti"))}
      ${grp("Hesab", r("logout", "Çıxış", "", "logout") + r("trash", "Hesabı sil", "", "delete:default", "danger"))}
      <p class="t-caption muted mt5" style="text-align:center">Sheasy 1.0.0</p></div>${Proto.nav("settings")}`;
    if (st === "logout") return base + dialog("Hesabdan çıxılsın?", "Bu telefondakı qeydlər və müştərilər silinəcək, serverdə qalacaq.", `<button class="btn block">Çıxış</button><button class="btn secondary block" data-go="default">Geri</button>`);
    if (st === "lang") return base + sheet("Dil", ["Azərbaycanca", "Русский", "English"].map((l, i) => `<button class="li" style="padding-left:0;padding-right:0" aria-pressed="${i === 0}"><span class="grow t-labelLg">${l}</span>${i === 0 ? `<span class="accent">${ic("check")}</span>` : ""}</button>`).join(""), "");
    return base;
  }
  // FB-11: address + «who sees it» card. Fields as in the build (name, phone, address, 13 sectors).
  const ADDR = "Nümunə küç. 12, «Çinar» kafesinin yanı";
  const ADDR200 = "Nümunə rayonu, Çinar yaşayış massivi, Nümunə küçəsi 12A, 3-cü blok, 4-cü mərtəbə, mənzil 58. Giriş həyət tərəfdən, «Lalə» gül dükanının yanındakı ağ qapı, domofon 58, avtobus dayanacağından 200 m sağa";
  function profile(st) {
    Proto.P.phone.classList.toggle("w360", st.startsWith("addr_360"));
    const sel = ["Manikür / Pedikür", "Kirpik / Qaş"];
    const all = [...SECTORS.slice(0, -1), "Fitnes", "Yoqa", "Pilates", "Digər"];
    const v = { default: "", error: "", addr_short: "Ev 7", addr_toolong: ADDR200 + " Zəng edin.", addr_link: "www.numune-link.az, Nümunə küç. 12", addr_phone: "Nümunə küç. 12, 050 000-00-07", addr_200: ADDR200 }[st] ?? ADDR;
    const n = [...v].length, pub = st === "addr_public", empty = !v;
    const aErr = { addr_short: "Ünvan ən azı 5 simvol olmalıdır", addr_toolong: "Ünvan ən çox 200 simvol ola bilər", addr_link: "Ünvanda link, @ işarəsi və ya telefon nömrəsi ola bilməz", addr_phone: "Ünvanda link, @ işarəsi və ya telefon nömrəsi ola bilməz", addr_server: "Ünvanı hərf və ya rəqəmlə yazın, görünməyən simvol olmasın" }[st];
    const address = `<label class="label t-labelSm mt5" for="addr">Ünvan (istəyə görə)</label>
      <div class="input${aErr ? " err" : ""}" style="padding-top:16px;padding-bottom:16px"><textarea id="addr" class="t-bodyMd" rows="1" placeholder="Təbriz küç. 12, «Gənclik» m/st yanı" style="min-height:0;height:auto;padding:0">${esc(v)}</textarea></div>
      <div class="row" style="align-items:flex-start;justify-content:space-between">${aErr ? `<div class="errmsg t-labelSm grow" role="alert">${ic("alert")}<span>${aErr}</span></div>` : `<div class="help t-caption grow">Evdə işləyirsinizsə, yalnız nişangah yazın, dəqiq ünvanı müştəriyə özünüz göndərin</div>`}
        ${n >= 180 ? `<span class="help t-caption${n > 200 ? " error-t" : ""}" aria-label="${n} / 200 simvol"${n > 200 ? ' style="color:var(--status-error)"' : ""}>${n}/200</span>` : ""}</div>`;
    // caption under the row, full card width: next to the plate and the switch it is a 3-line side note at 360 px (see addr_360_row)
    const cap = `<span class="t-bodySm${pub ? "" : " muted"}">${pub ? "Ünvan qeyd səhifənizdə hamıya görünür" : "Ünvanı online qeyd edən hər kəs görəcək. Adı və nömrəni yoxlamırıq"}</span>`, inRow = st === "addr_360_row";
    const who = `<button class="card mt3" style="display:block;width:100%;padding-top:var(--space-3);padding-bottom:var(--space-3);${pub ? "background:var(--status-warningSubtle);border-color:var(--status-warning)" : ""}" role="switch" aria-checked="${pub}" aria-label="Ünvanı hamı görsün" ${empty ? "disabled" : ""} data-go="${pub ? "addr_after" : "addr_public"}">
      <span class="row"><span class="plate${pub ? " warn" : ""}">${ic(pub ? "globe" : "cal")}</span>
      <span class="grow"><span class="t-labelLg" style="display:block${empty ? ";color:var(--text-tertiary)" : ""}">Hamı görsün</span>${inRow ? cap : ""}</span>
      <span class="switch${pub ? " on" : ""}"${empty ? ' style="opacity:.5"' : ""}></span></span>${inRow ? "" : `<span class="mt2" style="display:block">${cap}</span>`}</button>`;
    return `${sb()}<div class="scroll no-nav">${appbar("Profil")}
      ${field({ label: "Ad və soyad", value: st === "error" ? "A" : "Aynur Məmmədova", state: st === "error" ? "err" : "", error: st === "error" ? "Ad 2–60 hərfdən ibarət olmalıdır" : "" })}
      ${field({ cls: "mt5", label: "Telefon nömrəniz", prefix: "+994", value: "50 000-00-07", attrs: 'type="tel"', state: "ok", end: `<span class="success">${ic("check")}</span>`, help: "Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək" })}
      ${address}${who}
      <label class="label t-labelSm mt6">İxtisas</label><div class="tiles">${all.map((x) => { const on = sel.includes(x);
        return `<button class="tile${on ? " on" : ""}" aria-pressed="${on}"><span class="t-labelLg grow">${x}</span><span class="tick" aria-hidden="true">${on ? ic("check") : ""}</span></button>`; }).join("")}</div></div>
      <div class="bottombar"><button class="btn block" ${st === "error" || aErr ? "disabled" : ""}>Saxla</button></div>${st === "addr_network" ? toast("İnternet bağlantısı yoxdur", "wifiOff") : ""}`;
  }
  // grows 1 → 3 lines, then scrolls inside
  const bindProfile = (el) => { const t = el.querySelector("#addr"), lh = parseFloat(getComputedStyle(t).lineHeight);
    const fit = () => { t.style.height = "auto"; t.style.height = Math.min(t.scrollHeight, 3 * lh) + "px"; }; fit(); t.addEventListener("input", fit); };
  function del(st) {
    if (st === "deleted") return statusOver() + authScreen({ title: "Xoş gəldiniz!", icon: "phone", back: false, dots: dots(2, 1), sub: "Daxil olmaq üçün telefon nömrənizi daxil edin" },
      field({ label: "Telefon nömrəsi", prefix: "+994", placeholder: "50 123-45-67" }), `<button class="btn block" disabled>Davam et</button>`) + toast("Hesabınız silindi", "checkCircle", "top");
    const err = st === "wrong" ? "Nömrə və ya şifrə yanlışdır" : st === "locked" ? "Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin" : "";
    return `${sb()}<div class="scroll no-nav">${appbar("Hesabı sil")}
      <div class="plate danger" style="width:56px;height:56px;border-radius:var(--radius-lg)">${ic("alert").replace("<svg", '<svg style="width:28px;height:28px"')}</div>
      <h2 class="t-titleLg mt4">Hesab həmişəlik silinəcək</h2>
      <p class="t-bodyMd muted mt2">Bütün məlumatlarınız — xidmətlər, qeydlər, müştərilər — həmişəlik silinəcək. Online qeyd linkiniz işləməyəcək</p>
      <div class="card mt4">${["Profil və iş qrafiki", "Xidmətlər və qiymətlər", "Bütün qeydlər və müştərilər", "Online qeyd linki"].map((t) => `<div class="row" style="min-height:36px">${ic("x").replace("<svg", '<svg style="width:16px;height:16px;color:var(--status-error)"')}<span class="t-bodyMd">${t}</span></div>`).join("")}
        <p class="t-caption muted mt2">Bərpa etmək mümkün olmayacaq.</p></div>
      ${field({ label: "Təsdiq üçün şifrə", value: st === "default" ? "" : "••••••••••", placeholder: "••••••••", cls: "mt5", state: err ? "err" : "", error: err, disabled: st === "locked" })}</div>
      <div class="bottombar"><button class="btn danger block${st === "deleting" ? " loading" : ""}" ${st === "default" || st === "locked" ? "disabled" : ""} data-go="deleted">Hesabı həmişəlik sil</button></div>`;
  }

  // ---------- copy tables ----------
  const C = {
    password: [["Şifrə yaradın · Yeni şifrə yaradın", "Создайте пароль · Создайте новый пароль", "Create a password · Create a new password"], ["Yeni şifrə · Şifrəni təsdiqləyin", "Новый пароль · Подтвердите пароль", "New password · Confirm password"],
      ["Zəif / Orta / Yaxşı / Güclü", "Слабый / Средний / Хороший / Сильный", "Weak / Fair / Good / Strong"], ["Ən azı 8 simvol · Ən azı 1 hərf · Ən azı 1 rəqəm", "Минимум 8 символов · Минимум 1 буква · Минимум 1 цифра", "At least 8 characters · At least 1 letter · At least 1 digit"],
      ["Şifrələr uyğun gəlmir", "Пароли не совпадают", "Passwords don't match"], ["Şifrədə telefon nömrəniz olmamalıdır", "Пароль не должен содержать ваш номер телефона", "The password must not contain your phone number"],
      ["Şifrə çox uzundur. Daha qısa şifrə seçin", "Пароль слишком длинный. Выберите короче", "The password is too long. Choose a shorter one"], ["Bu şifrə çox sadədir. Başqa şifrə seçin", "Этот пароль слишком распространён. Выберите другой", "This password is too common. Choose another"],
      ["Davam etməklə İstifadə şərtləri və Məxfilik siyasəti ilə razılaşırsınız", "Продолжая, вы принимаете Условия использования и Политику конфиденциальности", "By continuing, you accept the Terms of Use and Privacy Policy"],
      ["Şərtlər yeniləndi. Zəhmət olmasa yenidən baxın", "Условия обновились. Пожалуйста, ознакомьтесь снова", "The terms have been updated. Please review them again"], ["Davam et · Şifrəni yenilə", "Продолжить · Обновить пароль", "Continue · Update password"]],
    forgot: [["Şifrəni bərpa edin", "Восстановите пароль", "Reset your password"], ["Qeydiyyatdan keçdiyiniz nömrəni daxil edin — SMS ilə kod göndərəcəyik", "Введите номер, на который вы зарегистрированы, — мы отправим код по SMS", "Enter the number you registered with — we'll send a code by SMS"],
      ["Kodu göndər", "Отправить код", "Send code"], ["{phone} nömrəsinə göndərilən 6 rəqəmli kodu daxil edin", "Введите 6-значный код, отправленный на {phone}", "Enter the 6-digit code sent to {phone}"], ["Kodu yenidən göndər: 0:42", "Отправить код снова: 0:42", "Resend code: 0:42"]],
    login: [["Şifrənizi daxil edin", "Введите пароль", "Enter your password"], ["Şifrə · Daxil ol · Şifrəni unutmusunuz?", "Пароль · Войти · Забыли пароль?", "Password · Log in · Forgot password?"], ["Nömrə və ya şifrə yanlışdır", "Неверный номер или пароль", "Incorrect number or password"],
      ["Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin", "Слишком много попыток. Повторите через 15 минут", "Too many attempts. Try again in 15 minutes"], ["Şifrəni SMS kodu ilə bərpa etsəniz, kilid dərhal açılır.", "Если восстановить пароль по SMS-коду, блокировка снимется сразу.", "Resetting the password by SMS code removes the lock immediately."]],
    sector: [["İxtisasınız nədir?", "Ваша специализация?", "Your specialization?"], ["İşlədiyiniz sahələri seçin. Online qeyd səhifənizdə göstəriləcək", "Выберите сферы, в которых работаете. Они будут на странице онлайн-записи", "Choose the areas you work in. They will appear on your booking page"],
      ["Manikür / Pedikür · Saç kəsmə / Düzəltmə · Saç boyama · Kirpik / Qaş · Kosmetologiya", "Маникюр / Педикюр · Стрижка / Укладка · Окрашивание волос · Ресницы / Брови · Косметология", "Manicure / Pedicure · Haircut / Styling · Hair coloring · Eyelashes / Brows · Cosmetology"],
      ["Masaj / SPA · Makiyaj / Vizaj · Bərbər · Döymə / Piersinq · Digər", "Массаж / СПА · Макияж / Визаж · Барбер · Тату / Пирсинг · Другое", "Massage / SPA · Makeup / Visage · Barber · Tattoo / Piercing · Other"],
      ["Saxla və davam et · Keç", "Сохранить и продолжить · Пропустить", "Save and continue · Skip"]],
    onbName: [["Adınız", "Ваше имя", "Your name"], ["Online qeyd səhifənizdə və salamlamada göstərilir", "Показывается на странице онлайн-записи и в приветствии", "Shown on your booking page and in the greeting"],
      ["Ad və soyad · Məs.: Aynur Məmmədova", "Имя и фамилия · Напр.: Айнур Мамедова", "Full name · E.g.: Aynur Mammadova"], ["Müştərilər sizi bu adla görəcək", "Клиенты увидят вас под этим именем", "Clients will see you by this name"],
      ["Ad 2–60 hərfdən ibarət olmalıdır", "Имя: от 2 до 60 букв", "Name must be 2–60 letters"], ["Telefon nömrəniz · +994 · 50 123-45-67", "Ваш номер телефона · +994 · 50 123-45-67", "Your phone number · +994 · 50 123-45-67"],
      ["Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək", "Клиенты будут звонить на этот номер после записи", "Clients will call this number after booking"],
      ["Nömrə 9 rəqəmdən ibarət olmalıdır", "Номер должен состоять из 9 цифр", "The number must have 9 digits"], ["Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin", "Не удаётся сохранить этот номер. Проверьте и попробуйте снова", "This number can't be saved. Check it and try again"],
      ["Davam et · Keç", "Продолжить · Пропустить", "Continue · Skip"]],
    onbHours: [["İş saatları", "Рабочие часы", "Working hours"], ["Müştərilər yalnız bu saatlarda online qeyd edə biləcək", "Клиенты смогут записаться онлайн только в эти часы", "Clients can book online only during these hours"], ["İş günləri · Saatlar · Başlama · Bitmə", "Рабочие дни · Часы · Начало · Конец", "Working days · Hours · Start · End"],
      ["Ən azı 1 iş günü seçin", "Выберите хотя бы 1 рабочий день", "Choose at least 1 working day"], ["Başlama vaxtı bitmə vaxtından əvvəl olmalıdır", "Начало должно быть раньше окончания", "Start must be before end"],
      ["Ümumi fasilə", "Общий перерыв", "Common break"], ["Bütün iş günlərinə tətbiq olunur. Bu vaxt online qeyd bağlıdır", "Применяется ко всем рабочим дням. В это время онлайн-запись закрыта", "Applies to all working days. Online booking is closed at this time"],
      ["Fasilənin başlama vaxtı bitmə vaxtından əvvəl olmalıdır", "Начало перерыва должно быть раньше окончания", "Break start must be before its end"], ["Fasilə iş saatlarının içində olmalıdır", "Перерыв должен быть внутри рабочих часов", "The break must be within working hours"],
      ["İstirahət günlərini və ayrı günlər üçün fasiləni sonra Ayarlar → İş qrafiki bölməsində dəyişə bilərsiniz.", "Выходные и перерыв для отдельных дней можно изменить позже: Настройки → График работы.", "You can change days off and breaks for single days later in Settings → Work schedule."], ["Saxla · Keç", "Сохранить · Пропустить", "Save · Skip"]],
    welcome: [["Xoş gəlmisiniz, {firstName}! · Xoş gəlmisiniz!", "Добро пожаловать, {firstName}! · Добро пожаловать!", "Welcome, {firstName}! · Welcome!"], ["Hesabınız hazırdır. Xidmətlərinizi əlavə edin və online qeyd linkinizi müştərilərlə paylaşın.", "Аккаунт готов. Добавьте услуги и поделитесь ссылкой онлайн-записи с клиентами.", "Your account is ready. Add your services and share your booking link with clients."], ["Başlayaq", "Начнём", "Let's start"]],
    home: [["Zəng et · Mesaj (appt_call · appt_message)", "Позвонить · Написать", "Call · Message"], ["Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! {masterName} (wa_reminder, только scheduled)", "Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! {masterName}", "Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! {masterName}"], ["Günortanız xeyir,", "Добрый день,", "Good afternoon,"], ["Online qeyd linkinizi paylaşın", "Поделитесь ссылкой онлайн-записи", "Share your booking link"], ["Müştərilər linklə özləri qeyd olunsun — siz bildiriş alacaqsınız.", "Пусть клиенты записываются сами по ссылке — вы получите уведомление.", "Let clients book themselves via the link — you'll get a notification."],
      ["Paylaş · Sonra", "Поделиться · Позже", "Share · Later"], ["Bu gün · Qeydlər · Məbləğ", "Сегодня · Записи · Сумма", "Today · Appointments · Amount"], ["Gözləyən qeydlər", "Предстоящие записи", "Upcoming appointments"], ["Bu gün qeyd yoxdur · SHEASY düyməsi ilə qeyd əlavə edin.", "Сегодня записей нет · Добавьте запись кнопкой SHEASY.", "No appointments today · Add one with the SHEASY button."],
      ["Yeni online qeyd · {client} · {service} · {date}, {time}", "Новая онлайн-запись · …", "New online booking · …"], ["Əsas · Təqvim · Müştərilər · Ayarlar", "Главная · Календарь · Клиенты · Настройки", "Home · Calendar · Clients · Settings"]],
    appt: [["Zəng et · Mesaj (appt_call · appt_message)", "Позвонить · Написать", "Call · Message"], ["Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! {masterName} (wa_reminder, только scheduled)", "Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! {masterName}", "Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! {masterName}"], ["Qeyd", "Запись", "Appointment"], ["Gözlənilir / Tamamlandı / Ləğv edildi / Gəlmədi", "Ожидается / Завершено / Отменено / Не пришёл", "Upcoming / Completed / Cancelled / No-show"], ["Online · Online adı: {name}", "Онлайн · Имя при онлайн-записи: {name}", "Online · Name on online booking: {name}"],
      ["Xidmət · Tarix · Vaxt · Müddət · Qiymət · Qeyd", "Услуга · Дата · Время · Длительность · Цена · Заметка", "Service · Date · Time · Duration · Price · Note"], ["Zəng et · Redaktə et · Ləğv et · Gözlənilir et", "Позвонить · Редактировать · Отменить · Вернуть в ожидаемые", "Call · Edit · Cancel · Mark as upcoming"],
      ["Qeyd ləğv edilsin? · Vaxt online qeyd üçün dərhal boşalacaq.", "Отменить запись? · Время сразу освободится для онлайн-записи.", "Cancel the appointment? · The time becomes free for online booking right away."], ["Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir", "Сообщите клиенту — Sheasy не отправляет клиенту уведомлений", "Let the client know — Sheasy does not notify clients"]],
    form: [["Yeni qeyd · Qeydi redaktə et", "Новая запись · Редактировать запись", "New appointment · Edit appointment"], ["Müştəri · Ad və ya nömrə ilə axtarın", "Клиент · Поиск по имени или номеру", "Client · Search by name or number"], ["Yeni müştəri · Mövcuddan seç · Telefon (istəyə görə)", "Новый клиент · Выбрать из списка · Телефон (необязательно)", "New client · Pick existing · Phone (optional)"],
      ["Xidmət · Başqa xidmət", "Услуга · Другая услуга", "Service · Other service"], ["Tarix · Vaxt · Müddət · Qiymət · Qeyd", "Дата · Время · Длительность · Цена · Заметка", "Date · Time · Duration · Price · Note"], ["Müştəri seçin · Xidmət seçin və ya adını yazın", "Выберите клиента · Выберите услугу или введите название", "Choose a client · Choose a service or type its name"],
      ["Bu vaxtda artıq qeyd var. Yenə də saxlansın?", "На это время уже есть запись. Всё равно сохранить?", "There is already an appointment at this time. Save anyway?"], ["Yenə də saxla · Geri", "Всё равно сохранить · Назад", "Save anyway · Back"]],
    services: [["Xidmətlər · Xidmət əlavə et", "Услуги · Добавить услугу", "Services · Add service"], ["Hələ xidmət yoxdur · İlk xidməti əlavə edin", "Услуг пока нет · Добавьте первую услугу", "No services yet · Add your first service"], ["Müştərilər online qeyddə bu siyahıdan seçəcək.", "Клиенты выберут услугу из этого списка при онлайн-записи.", "Clients pick from this list when booking online."],
      ["Gizli", "Скрыта", "Hidden"], ["Yeni xidmət · Xidmətin adı · Müddət · Qiymət · Başqa…", "Новая услуга · Название услуги · Длительность · Цена · Другое…", "New service · Service name · Duration · Price · Other…"], ["Online qeyddə göstər · Söndürsəniz, xidmət siyahıda «Gizli» qalır", "Показывать в онлайн-записи · Если выключить, услуга останется в списке как «Скрыта»", "Show in online booking · If off, the service stays in the list as Hidden"],
      ["Bu adda xidmət artıq var", "Услуга с таким названием уже есть", "A service with this name already exists"], ["Xidmət silinsin? Mövcud qeydlər dəyişməyəcək", "Удалить услугу? Существующие записи не изменятся", "Delete service? Existing appointments will not change"]],
    clients: [["Müştərilər", "Клиенты", "Clients"], ["Ad və ya nömrə ilə axtarın", "Поиск по имени или номеру", "Search by name or number"], ["{n} vizit · son: {date} · Hələ vizit yoxdur · Nömrə yoxdur", "{n} визит(ов) · последний: {date} · Визитов пока нет · Нет номера", "{n} visits · last: {date} · No visits yet · No number"],
      ["Hələ müştəri yoxdur · Müştərilər qeydlərdən avtomatik əlavə olunur", "Клиентов пока нет · Клиенты добавляются автоматически из записей", "No clients yet · Clients are added automatically from appointments"], ["Heç nə tapılmadı", "Ничего не найдено", "Nothing found"]],
    client: [["Vizit · Ümumi məbləğ · Növbəti qeyd", "Визиты · Общая сумма · Следующая запись", "Visits · Total spent · Next appointment"], ["Qeydlər · Tarixçə · Redaktə et", "Заметки · История · Редактировать", "Notes · History · Edit"], ["Zəng et · Nömrə əlavə et", "Позвонить · Добавить номер", "Call · Add number"],
      ["Müştərini redaktə et · Ad · Telefon", "Редактировать клиента · Имя · Телефон", "Edit client · Name · Phone"], ["Bu nömrə ilə başqa müştəri var", "Клиент с этим номером уже есть", "Another client has this number"]],
    online: [["Online qeyd · Sizin linkiniz", "Онлайн-запись · Ваша ссылка", "Online booking · Your link"], ["Kopyala · Paylaş · Kopyalandı", "Копировать · Поделиться · Скопировано", "Copy · Share · Copied"],
      ["Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir — ləğv və ya dəyişiklik üçün sizə zəng edəcək", "Ваш номер показывается клиенту после записи — для отмены или переноса он позвонит вам", "Your number is shown to the client after booking — they'll call you to cancel or reschedule"],
      ["Online qeyd üçün tamamlayın: · Adınızı yazın · Ən azı 1 xidmət əlavə edin · İş saatlarını təyin edin · Online qeydi aktiv edin", "Для онлайн-записи заполните: · Укажите имя · Добавьте хотя бы 1 услугу · Укажите рабочие часы · Включите онлайн-запись", "To enable online booking, complete: · Add your name · Add at least 1 service · Set working hours · Turn on online booking"],
      ["Hazır olana qədər müştərilər linkdə «Usta hazırda online qeyd qəbul etmir» görür.", "Пока всё не готово, клиенты видят по ссылке «Мастер сейчас не принимает онлайн-записи».", "Until ready, clients see “The master is not accepting online bookings right now”."],
      ["Online qeyd aktivdir · Söndürülüb — link işləyir, amma qeyd qəbul etmir", "Онлайн-запись включена · Выключена — ссылка открывается, но записи не принимаются", "Online booking is on · Off — the link opens but takes no bookings"],
      ["Qeydlər arasında fasilə · Yalnız online qeydlərə tətbiq olunur · Yoxdur", "Перерыв между записями · Только для онлайн-записей · Нет", "Break between appointments · Online bookings only · None"], ["Online qeydlər arasında hazırlıq üçün boş vaxt. Mövcud qeydlərə təsir etmir.", "Свободное время на подготовку между онлайн-записями. Не влияет на существующие записи.", "Free prep time between online bookings. Does not affect existing appointments."],
      ["Linki dəyiş · Köhnə link də işləyəcək · Bu link boşdur", "Изменить ссылку · Старая ссылка тоже будет работать · Ссылка свободна", "Change link · The old link will keep working · This link is available"], ["Bu link artıq tutulub · 3–30 simvol: latın hərfləri, rəqəmlər, «-» · Bu link istifadə edilə bilməz", "Эта ссылка уже занята · 3–30 символов: латиница, цифры, «-» · Эту ссылку нельзя использовать", "This link is taken · 3–30 characters: latin letters, digits, “-” · This link cannot be used"],
      ["Linki 30 gündə 3 dəfədən çox dəyişmək olmaz", "Ссылку можно менять не чаще 3 раз за 30 дней", "You can change the link up to 3 times in 30 days"], ["Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz · Ayarları aç", "Уведомления выключены — вы можете пропустить новые записи · Открыть настройки", "Notifications are off — you may miss new bookings · Open settings"],
      ["Yeni online qeydlər haqqında dərhal xəbər tutun", "Сразу узнавайте о новых онлайн-записях", "Get notified about new online bookings right away"], ["Müştəri linkinizlə qeyd olunan kimi telefonunuza bildiriş gələcək.", "Как только клиент запишется по вашей ссылке, придёт уведомление.", "As soon as a client books via your link, you'll get a notification."], ["İcazə ver · Sonra", "Разрешить · Позже", "Allow · Later"],
      ["Mənə online yazılın: {publicUrl} (текст «Paylaş»)", "Запишитесь ко мне онлайн: {publicUrl}", "Book with me online: {publicUrl}"]],
    settings: [["Ayarlar", "Настройки", "Settings"], ["Biznes · Xidmətlər · İş qrafiki · Online qeyd · Aktiv", "Бизнес · Услуги · График работы · Онлайн-запись · Вкл.", "Business · Services · Work schedule · Online booking · On"], ["Tətbiq · Dil · Tema · Sistem", "Приложение · Язык · Тема · Системная", "App · Language · Theme · System"],
      ["Hüquqi · İstifadə şərtləri · Məxfilik siyasəti", "Правовое · Условия использования · Политика конфиденциальности", "Legal · Terms of Use · Privacy Policy"], ["Hesab · Çıxış · Hesabı sil", "Аккаунт · Выйти · Удалить аккаунт", "Account · Log out · Delete account"],
      ["Hesabdan çıxılsın? · Bu telefondakı qeydlər və müştərilər silinəcək, serverdə qalacaq.", "Выйти из аккаунта? · Записи и клиенты удалятся с этого телефона, на сервере останутся.", "Log out? · Appointments and clients are removed from this phone and stay on the server."]],
    profile: [["Profil · Ad və soyad · Telefon nömrəniz · İxtisas", "Профиль · Имя и фамилия · Ваш номер телефона · Специализация", "Profile · Full name · Your phone number · Specialisation"], ["Ünvan (istəyə görə)", "Адрес (необязательно)", "Address (optional)"],
      ["Təbriz küç. 12, «Gənclik» m/st yanı", "ул. Тебриз 12, у м. «Гянджлик»", "12 Tabriz St, near Ganjlik metro"], ["Evdə işləyirsinizsə, yalnız nişangah yazın, dəqiq ünvanı müştəriyə özünüz göndərin", "Если работаете дома, укажите только ориентир, а точный адрес отправьте клиенту сами", "If you work from home, enter only a landmark and send the exact address to the client yourself"], ["Hamı görsün", "Видно всем", "Visible to everyone"],
      ["Ünvanı online qeyd edən hər kəs görəcək. Adı və nömrəni yoxlamırıq", "Адрес увидит каждый, кто запишется онлайн. Имя и номер мы не проверяем", "Anyone who books online will see the address. We don't verify names or numbers"], ["Ünvan qeyd səhifənizdə hamıya görünür", "Адрес виден всем на странице записи", "The address is visible to everyone on your booking page"],
      ["Ünvan ən azı 5 simvol olmalıdır", "Адрес — минимум 5 символов", "Address must be at least 5 characters"], ["Ünvan ən çox 200 simvol ola bilər", "Адрес — максимум 200 символов", "Address can be at most 200 characters"],
      ["Ünvanda link, @ işarəsi və ya telefon nömrəsi ola bilməz", "В адресе не может быть ссылки, знака @ или номера телефона", "The address can't contain a link, @ or a phone number"], ["Ünvanı hərf və ya rəqəmlə yazın, görünməyən simvol olmasın", "Напишите адрес буквами или цифрами, без невидимых символов", "Write the address with letters or digits, without invisible characters"]],
    del: [["Hesabı sil · Hesab həmişəlik silinəcək", "Удалить аккаунт · Аккаунт будет удалён навсегда", "Delete account · Your account will be deleted permanently"], ["Bütün məlumatlarınız — xidmətlər, qeydlər, müştərilər — həmişəlik silinəcək. Online qeyd linkiniz işləməyəcək", "Все ваши данные — услуги, записи, клиенты — будут удалены навсегда. Ссылка онлайн-записи перестанет работать", "All your data — services, appointments, clients — will be deleted permanently. Your booking link will stop working"],
      ["Profil və iş qrafiki · Xidmətlər və qiymətlər · Bütün qeydlər və müştərilər · Online qeyd linki · Bərpa etmək mümkün olmayacaq.", "Профиль и график · Услуги и цены · Все записи и клиенты · Ссылка онлайн-записи · Восстановить будет нельзя.", "Profile and schedule · Services and prices · All appointments and clients · Booking link · This cannot be undone."],
      ["Təsdiq üçün şifrə", "Пароль для подтверждения", "Password to confirm"], ["Hesabı həmişəlik sil", "Удалить навсегда", "Delete permanently"], ["Hesabınız silindi", "Аккаунт удалён", "Your account has been deleted"]],
  };

  const screens = [
    { id: "password", name: "Регистрация: пароль", task: "UI-21", onGradient: true, render: (s) => password(s), copy: C.password,
      states: [["empty", "Пусто"], ["weak", "Zəif (нет цифры)"], ["fair", "Orta"], ["strong", "Güclü + совпадает"], ["mismatch", "Не совпадает"], ["phone", "Содержит номер"], ["long", "> 72 байт"], ["common", "Частый пароль (сервер)"], ["legal", "Условия обновились"], ["loading", "Отправка"]],
      note: "Изменение существующего экрана Figma (D-19, один вариант): градиент — только бренд (D-26); подзаголовок «Minimum 8 simvol…» заменён чек-листом правил под полем (меняют цвет по мере ввода); строка Terms/Privacy — над кнопкой, ссылки открываются во встроенном браузере. 6 точек: телефон, OTP, пароль, сфера, имя, часы." },
    { id: "forgot", name: "Сброс пароля", task: "UI-21", onGradient: true, render: forgot, copy: C.forgot, states: [["phone", "Телефон"], ["otp", "Код"], ["newpass", "Новый пароль"]],
      note: "Те же компоненты, что в регистрации, 3 точки. На шаге нового пароля строки Terms/Privacy нет. После успеха — Home, другие сессии разлогинены (сервер)." },
    { id: "login", name: "Вход: пароль", task: "UI-21", onGradient: true, render: login, copy: C.login, states: [["default", "Пусто"], ["invalid", "Неверно"], ["locked", "Блокировка 15 мин"]] },
    { id: "sector", name: "Онбординг: сфера", task: "UI-22", render: sector, copy: C.sector, states: [["none", "Ничего не выбрано"], ["some", "Выбрано 2"], ["saving", "Сохранение"]],
      note: "D-91: спокойная оболочка A2-sign-in, прогресс 3 точки (сфера → имя → часы) при любом способе входа. Назад нет — аккаунт уже создан. 0 выбранных → «Saxla və davam et» неактивна, можно «Keç»." },
    { id: "onbname", name: "Онбординг: имя + телефон", task: "UI-22", render: onbName, copy: C.onbName, states: [["empty", "Пусто"], ["prefilled", "Имя пришло заполненным"], ["name_error", "Ошибка имени"], ["phone_typing", "Телефон: ввод (8 цифр)"], ["phone_incomplete", "Телефон: неполный после ухода из поля"], ["filled", "Имя + телефон верны"], ["phone_server", "Телефон: ошибка сервера"], ["saving", "Сохранение"]],
      note: "Префикс +994 фиксирован, маска XX XXX-XX-XX, клавиатура цифровая. При 8 цифрах «Davam et» неактивна; ошибка «9 rəqəm» — только после ухода из поля или нажатия кнопки. Оба поля необязательны; отправляются только заполненные." },
    { id: "onbhours", name: "Онбординг: рабочие часы", task: "UI-22, FB-12", render: onbHours, bind: bindHours, copy: C.onbHours, states: [["default", "Пн–Сб 10–19, перерыв 13–14 (по умолчанию)"], ["break_off", "Перерыв выключен"], ["break_picker", "Перерыв: колесо времени"], ["break_outside", "Ошибка: перерыв вне часов"], ["break_order", "Ошибка: начало перерыва ≥ конца"], ["oneday", "Выбран один день"], ["small", "360×640: начало экрана"], ["small_error", "360×640: ошибка прокручена в видимую область"], ["picker", "Часы: колесо времени"], ["order", "Ошибка: начало часов ≥ конца"], ["none", "Ни одного дня"], ["saving", "Сохранение"]],
      note: "Компонент WorkHoursPicker (переиспользуется в «İş qrafiki»). FB-12: карточка «Ümumi fasilə» включена по умолчанию (13:00–14:00), действует на все выбранные дни; выходные и перерыв для одного дня — позже в Ayarlar → İş qrafiki (баннер). На 360×640 «Saxla» всегда видна (нижняя панель закреплена), содержимое под ней прокручивается; ошибка перерыва сама прокручивается в видимую область." },
    { id: "welcome", name: "Welcome", task: "UI-22", render: welcome, copy: C.welcome, states: [["named", "С именем"], ["noname", "Без имени"], ["saving", "Отправка onboardingCompleted"]],
      note: "Без прогресса. Иконка Two Anchors вместо градиентной плитки (D-26/D-91: градиент только у бренда). Конфетти из кода можно оставить; при «уменьшить движение» — не играет." },
    { id: "home", name: "Home R1", task: "UI-25", render: home, copy: C.home, states: [["data", "Данные"], ["new", "Новый мастер + «поделитесь ссылкой»"], ["empty", "Сегодня пусто"], ["loading", "Загрузка"], ["push", "Push в foreground"]],
      note: "UI-32: на карточке — две иконки 44×44 «Zəng et» / «Mesaj» справа в строке бейджей (D-60, D-102). У третьей записи (Aysel) нет телефона — кнопок нет, карточка как раньше. Тап по иконке не открывает деталь. D-41: без недельной карточки и без колокола; 4-я вкладка «Müştərilər». «Bu gün»: число и сумма не отменённых записей. Баннер «Online qeyd linkinizi paylaşın» — пока нет ни одной онлайн-записи (можно закрыть «Sonra»)." },
    { id: "appt", name: "Детали записи", task: "UI-25", render: appt, copy: C.appt,
      states: [["scheduled", "Ожидается, будущая (ручная)"], ["online", "Онлайн, будущая"], ["started", "Онлайн, уже началась"], ["completed", "Tamamlandı"], ["no_show", "Gəlmədi"], ["cancelled", "Отменена"], ["cancel_confirm", "Подтверждение отмены"], ["nophone", "Клиент без телефона"], ["cancel_hint", "Отменена онлайн: подсказка + Zəng et"]],
      note: "UI-32: «Zəng et» + «Mesaj» — один ряд под шапкой, одинаковый размер (D-60, D-102). Без телефона — ни строки телефона, ни кнопок. «Mesaj» с текстом напоминания только у scheduled. «Tamamlandı» / «Gəlmədi» — только после начала записи. «Zəng et» — синий (действие, не успех; P-7). Отмена — одно подтверждение, затем для онлайн-записи подсказка «Müştəriyə xəbər verin…»." },
    { id: "form", name: "Новая / редактирование записи", task: "UI-26", render: form, copy: C.form,
      states: [["empty", "Пусто"], ["search", "Поиск клиента"], ["newclient", "Новый клиент"], ["filled", "Заполнено"], ["custom", "Другая услуга"], ["validation", "Ошибки"], ["overlap", "Пересечение"], ["edit", "Редактирование"], ["saving", "Сохранение"]],
      note: "Лист на весь экран над календарём (тап по SHEASY). Услуги — чипы (частые сверху), «Başqa xidmət» — своё название. Длительность и цена подставляются из услуги и редактируются." },
    { id: "services", name: "Услуги", task: "UI-23", render: services, copy: C.services,
      states: [["list", "Список"], ["empty", "Пусто"], ["loading", "Загрузка"], ["error", "Ошибка"], ["new", "Новая услуга"], ["edit", "Редактирование"], ["dup", "Дубликат имени"], ["delete", "Удаление"], ["saving", "Сохранение"]] },
    { id: "clients", name: "Клиенты: список", task: "UI-27", render: clients, copy: C.clients, states: [["list", "Список"], ["search", "Поиск «ley»"], ["nores", "Ничего не найдено"], ["empty", "Пусто"], ["loading", "Загрузка"], ["error", "Ошибка"]] },
    { id: "client", name: "Клиент: карточка", task: "UI-27", render: client, copy: C.client, states: [["detail", "Карточка"], ["nophone", "Без телефона"], ["edit", "Редактирование"], ["exists", "Номер занят"]] },
    { id: "online", name: "Online qeyd + push pre-prompt", task: "UI-28/29", render: online, copy: C.online,
      states: [["ready", "Готово"], ["notready", "Не готово (чек-лист)"], ["off", "Выключено"], ["pushoff", "Push запрещены"], ["copied", "Скопировано"], ["buffer", "Буфер"], ["slug", "Slug: свободен"], ["slug-taken", "Slug: занят"],
        ["slug-invalid", "Slug: формат"], ["slug-reserved", "Slug: зарезервирован"], ["slug-limit", "Slug: лимит смен"], ["slug-saving", "Slug: сохранение"], ["preprompt", "Push pre-prompt (UI-29)"]],
      note: "Ссылка показывается как вернул API (publicUrl). Чек-лист показывает все 4 пункта: выполненные — с галочкой и неактивны, это даёт ощущение прогресса. Pre-prompt — при первом открытии экрана, системный диалог только после «İcazə ver»." },
    { id: "settings", name: "Настройки", task: "UI-30", render: settings, copy: C.settings, states: [["default", "Список"], ["logout", "Выход"], ["lang", "Язык"]] },
    { id: "profile", name: "Профиль", task: "UI-30, FB-11", render: profile, bind: bindProfile, copy: C.profile, states: [["default", "Адрес пустой, переключатель неактивен"], ["addr_after", "Адрес есть, видит каждый, кто записался онлайн"], ["addr_public", "Адрес есть, видят все"], ["addr_short", "Ошибка: коротко"], ["addr_toolong", "Ошибка: длинно"], ["addr_link", "Ошибка: ссылка"], ["addr_phone", "Ошибка: номер телефона"], ["addr_200", "Адрес на 200 знаков"], ["addr_server", "Ошибка сервера 400 под полем"], ["addr_network", "Нет сети"], ["addr_360", "360 px: подпись под строкой (раскладка)"], ["addr_360_row", "360 px: подпись в строке (отклонено, для сравнения)"], ["error", "Ошибка имени"]] },
    { id: "delete", name: "Удаление аккаунта", task: "UI-30", render: del, copy: C.del, states: [["default", "Пусто"], ["filled", "Пароль введён"], ["wrong", "Неверный пароль"], ["locked", "Блокировка"], ["deleting", "Удаление"], ["deleted", "Готово → Login"]],
      note: "Одно подтверждение (D-46): предупреждение + пароль + красная кнопка, без второго диалога." },
  ];
  Proto.start({
    title: "Mobile R1 — экраны UI-21…UI-30",
    intro: "Один вариант на экран (изменения существующего флоу, D-19). «İş qrafiki» — отдельный прототип ../schedule/. Клики по элементам переключают состояния; нижняя навигация работает.",
    navMap: { home: "home", cal: "appt", clients: "clients", settings: "settings" }, fab: "form:empty",
    screens,
  });
})();
