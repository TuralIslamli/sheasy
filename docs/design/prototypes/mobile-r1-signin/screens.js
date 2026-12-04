/* UI-21 (D-56) sign-in by email code + Google + Apple — 3 composition variants (A / B / C) for Tural to choose.
   Main state of every screen only; full state list comes in specs/screens/A2-sign-in.md after the choice. Mock data only. */
(function () {
  "use strict";
  const { ic, appbar, field, P } = Proto;
  const S = P.S;
  S.variant = new URLSearchParams(location.search).get("v") || "a";
  S.os = new URLSearchParams(location.search).get("os") || "ios";
  const sb = Proto.statusbar;
  const EMAIL = "aynur@salon.az";
  const SLOGAN = "Siz — peşəkar. Qalanı bizdə.";

  // ---------- brand + provider artwork (production: official asset files, not these copies) ----------
  const twoAnchors = (size, plain) => `<svg class="logo" width="${size}" height="${size}" viewBox="0 0 1024 1024" role="img" aria-label="Sheasy">
    ${plain ? `<rect width="1024" height="1024" rx="225" fill="#FFFFFF" fill-opacity="0.16"/>` : `<defs><linearGradient id="ga${size}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1A56DB"/><stop offset="1" stop-color="#3B82F6"/></linearGradient></defs><rect width="1024" height="1024" rx="225" fill="url(#ga${size})"/>`}
    <path d="M 720 320 C 720 240, 280 240, 280 460 C 280 540, 720 540, 720 660 C 720 780, 280 780, 280 700" fill="none" stroke="#FFFFFF" stroke-width="88" stroke-linecap="round" stroke-linejoin="round"/>
    <circle cx="720" cy="320" r="68" fill="#FFFFFF"/><circle cx="280" cy="700" r="68" fill="#FFFFFF"/></svg>`;
  const APPLE = `<svg viewBox="0 0 814 1000" aria-hidden="true"><path fill="currentColor" d="M788.1 340.9c-5.8 4.5-108.2 62.2-108.2 190.5 0 148.4 130.3 200.9 134.2 202.2-.6 3.2-20.7 71.9-68.7 141.9-42.8 61.6-87.5 123.1-155.5 123.1s-85.5-39.5-164-39.5c-76.5 0-103.7 40.8-165.9 40.8s-105.6-57-155.5-127C46.7 790.7 0 663 0 541.8c0-194.4 126.4-297.5 250.8-297.5 66.1 0 121.2 43.4 162.7 43.4 39.5 0 101.1-46 176.3-46 28.5 0 130.9 2.6 198.3 99.2zm-234-181.5c31.1-36.9 53.1-88.1 53.1-139.3 0-7.1-.6-14.3-1.9-20.1-50.6 1.9-110.8 33.7-147.1 75.8-28.5 32.4-55.1 83.6-55.1 135.5 0 7.8 1.3 15.6 1.9 18.1 3.2.6 8.4 1.3 13.6 1.3 45.4 0 102.5-30.4 135.5-71.3z"/></svg>`;
  const GOOGLE = `<svg viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/></svg>`;
  const MAIL = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect width="20" height="16" x="2" y="4" rx="2"/><path d="m22 7-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 7"/></svg>';

  // ---------- shared pieces ----------
  const buttons = () => `<div class="sbtns">
    ${S.os === "ios" ? `<button class="sbtn apple"><span class="gl">${APPLE}</span>Apple ilə davam et</button>` : ""}
    <button class="sbtn google"><span class="gl">${GOOGLE}</span>Google ilə davam et</button>
    <button class="sbtn email" data-go="email:default"><span class="gl">${MAIL}</span>E-poçt ilə davam et</button></div>`;
  const legal = () => `<p class="legal t-bodySm">Davam etməklə <a href="#" class="linkbtn">İstifadə şərtləri</a> və <a href="#" class="linkbtn">Məxfilik siyasəti</a> ilə razılaşırsınız</p>`;
  const emailField = () => field({ label: "E-poçt", value: EMAIL, state: "focus", attrs: 'type="email" autocomplete="email" inputmode="email"' });
  const cells = () => `<div class="cells" role="group" aria-label="6 rəqəmli kod">${["4", "7", "", "", "", ""].map((d, i) => `<div class="cell${i === 2 ? " focus" : ""}"><span class="t-titleLg">${d}</span></div>`).join("")}</div>`;
  const codeExtras = (left) => `<p class="t-bodySm muted mt4" ${left ? "" : 'style="text-align:center"'}>Məktub gəlmədi? «Spam» qovluğunu yoxlayın</p>
    <p class="t-bodySm muted mt2" ${left ? "" : 'style="text-align:center"'}>42 san sonra yenidən göndərmək olar</p>`;
  const changeEmail = () => `<button class="btn ghost block" data-go="email:default">E-poçtu dəyiş</button>`;
  const sentTo = () => `<span class="email-strong">${EMAIL}</span> ünvanına göndərilən 6 rəqəmli kodu daxil edin`;

  // ---------- Variant A — quiet, centred (Linear / Notion) ----------
  const A = {
    signin: () => `${sb()}<div class="va"><div class="hero">${twoAnchors(80)}<div class="wm">sheasy</div><p class="t-bodyMd muted">${SLOGAN}</p></div>${buttons()}${legal()}</div>`,
    email: () => `${sb()}<div class="flow"><div class="content">${appbar("", { right: "" })}<h1 class="t-titleXl">E-poçtunuzu daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px">Təsdiq kodunu bu ünvana göndərəcəyik</p>${emailField()}</div><button class="btn block" data-go="code:default">Kodu göndər</button></div>`,
    code: () => `${sb()}<div class="flow"><div class="content">${appbar("", { right: "" })}<h1 class="t-titleXl">Kodu daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px">${sentTo()}</p>${cells()}${codeExtras(true)}</div>${changeEmail()}</div>`,
  };

  // ---------- Variant B — brand stage + sheet (Revolut / Booksy) ----------
  const stage = (h, inner) => `<div class="vb-stage" style="height:${h}px"><span class="circle" style="width:260px;height:260px;right:-80px;top:-60px"></span><span class="circle" style="width:160px;height:160px;left:-60px;bottom:-40px"></span>${inner}</div>`;
  const B = {
    signin: () => `<div class="on-gradient" style="position:absolute;top:0;left:0;right:0;z-index:7">${sb()}</div>` + stage(520, `<div style="position:relative">${twoAnchors(88, true)}</div><div class="wm">sheasy</div><p class="slogan t-titleXl">${SLOGAN}</p>`)
      + `<div class="vb-sheet">${buttons()}${legal()}</div>`,
    email: () => `<div style="position:absolute;top:0;left:0;right:0;z-index:7;color:var(--text-onAccent)">${sb().replace('class="statusbar"', 'class="statusbar" style="color:inherit"')}</div>`
      + `<div class="auth-head"><span class="circle" style="width:180px;height:180px;right:-50px;top:-40px"></span><div class="bar"><button class="iconbtn" aria-label="Geri" data-go="signin:default">${ic("left")}</button></div>
        <div class="plate">${MAIL}</div><h1 class="t-titleXl">E-poçtunuzu daxil edin</h1></div>
        <div class="auth-body" style="padding-bottom:0"><p class="t-bodyMd muted" style="margin-bottom:20px">Təsdiq kodunu bu ünvana göndərəcəyik</p>${emailField()}</div>
        <div class="bottombar plain"><button class="btn block" data-go="code:default">Kodu göndər</button></div>`,
    code: () => `<div style="position:absolute;top:0;left:0;right:0;z-index:7;color:var(--text-onAccent)">${sb().replace('class="statusbar"', 'class="statusbar" style="color:inherit"')}</div>`
      + `<div class="auth-head"><span class="circle" style="width:180px;height:180px;right:-50px;top:-40px"></span><div class="bar"><button class="iconbtn" aria-label="Geri" data-go="email:default">${ic("left")}</button></div>
        <div class="plate">${ic("lock")}</div><h1 class="t-titleXl">Kodu daxil edin</h1></div>
        <div class="auth-body" style="padding-bottom:0"><p class="t-bodyMd muted" style="margin-bottom:20px">${sentTo()}</p>${cells()}${codeExtras(false)}</div>
        <div class="bottombar plain">${changeEmail()}</div>`,
  };

  // ---------- Variant C — «day line»: the Two Anchors story as an illustration (start → end of the working day) ----------
  const dayLine = () => `<div class="vc-art" aria-hidden="true"><svg viewBox="0 0 390 330" preserveAspectRatio="none" class="logo">
      <defs><linearGradient id="gc" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1A56DB"/><stop offset="1" stop-color="#3B82F6"/></linearGradient></defs>
      <path d="M 56 70 C 380 60, 380 160, 195 165 C 10 170, 10 270, 334 262" fill="none" stroke="url(#gc)" stroke-width="10" stroke-linecap="round"/>
      <circle cx="56" cy="70" r="14" fill="#1A56DB"/><circle cx="334" cy="262" r="14" fill="#3B82F6"/></svg>
      <span class="vc-chip t-labelSmStrong" style="left:28px;top:96px">09:00</span><span class="vc-chip t-labelSmStrong" style="right:26px;top:212px">19:00</span>
      <span class="vc-appt" style="left:236px;top:72px"><i></i><i></i></span><span class="vc-appt" style="left:150px;top:128px"><i></i><i></i></span><span class="vc-appt" style="left:60px;top:186px"><i></i><i></i></span></div>`;
  const anchors = (step) => `<div class="anchors" role="img" aria-label="Addım ${step} / 2"><i class="on"></i><b class="${step === 2 ? "on" : ""}"></b><i class="${step === 2 ? "on" : ""}"></i></div>`;
  const C = {
    signin: () => `${sb()}${dayLine()}<div class="vc-body"><div class="wm">sheasy</div><p class="slogan t-titleMd muted" style="margin-bottom:24px">${SLOGAN}</p>${buttons()}${legal()}</div>`,
    email: () => `${sb()}<div class="flow"><div class="content">${appbar("", { right: anchors(1) + '<span style="width:12px"></span>' })}<h1 class="t-titleXl" style="font-size:30px;line-height:36px">E-poçtunuzu<br>daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px">Təsdiq kodunu bu ünvana göndərəcəyik</p>${emailField()}</div><button class="btn block" data-go="code:default">Kodu göndər</button></div>`,
    code: () => `${sb()}<div class="flow"><div class="content">${appbar("", { right: anchors(2) + '<span style="width:12px"></span>' })}<h1 class="t-titleXl" style="font-size:30px;line-height:36px">Kodu<br>daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px">${sentTo()}</p>${cells()}${codeExtras(true)}</div>${changeEmail()}</div>`,
  };
  const V = { a: A, b: B, c: C };
  const NAMES = { a: "A · Тихий центр", b: "B · Бренд-сцена", c: "C · Линия дня" };

  const COPY = {
    signin: [["Apple ilə davam et", "Продолжить с Apple", "Continue with Apple"], ["Google ilə davam et", "Продолжить с Google", "Continue with Google"], ["E-poçt ilə davam et", "Продолжить с e-mail", "Continue with email"],
      ["Davam etməklə {İstifadə şərtləri} və {Məxfilik siyasəti} ilə razılaşırsınız", "Продолжая, вы принимаете {Условия использования} и {Политику конфиденциальности}", "By continuing, you accept the {Terms of Use} and {Privacy Policy}"],
      ["Siz — peşəkar. Qalanı bizdə. (слоган из Splash; ключа в release-1 §9 нет)", "Вы — профессионал. Остальное — на нас.", "You're the pro. We handle the rest."]],
    email: [["E-poçtunuzu daxil edin", "Введите e-mail", "Enter your email"], ["Təsdiq kodunu bu ünvana göndərəcəyik", "Мы отправим код подтверждения на этот адрес", "We will send a verification code to this address"], ["Kodu göndər", "Отправить код", "Send code"]],
    code: [["Kodu daxil edin", "Введите код", "Enter the code"], ["{email} ünvanına göndərilən 6 rəqəmli kodu daxil edin", "Введите 6-значный код, отправленный на {email}", "Enter the 6-digit code sent to {email}"],
      ["Məktub gəlmədi? «Spam» qovluğunu yoxlayın", "Письма нет? Проверьте папку «Спам»", "No email? Check your Spam folder"], ["{seconds} san sonra yenidən göndərmək olar", "Повторно можно через {seconds} с", "You can resend in {seconds} s"], ["E-poçtu dəyiş", "Изменить e-mail", "Change email"]],
  };
  const NOTES = {
    a: "<b>A · Тихий центр</b> (Linear, Notion). Фон экрана, иконка Two Anchors 80 + вордмарк + слоган по центру, кнопки у большого пальца. Email и Code — обычные экраны с app bar, как остальное приложение. Плюсы: самый нативный, одинаково хорош в light/dark, дешевле всего в Flutter. Минусы: бренд «тихий», первое впечатление нейтральное.",
    b: "<b>B · Бренд-сцена</b> (Revolut, Booksy). Верх — бренд-градиент с белой иконкой и слоганом крупно, снизу «лист» с кнопками. Email и Code — существующая шапка auth-head из Figma. Плюсы: сильное первое впечатление, преемственность с текущим auth-флоу в Figma. Минусы: в тёмной теме градиент — самое яркое пятно; белый текст на градиенте проходит AA только крупным (≥ 24); кнопка Apple белая на тёмном листе, чёрная — на светлом.",
    c: "<b>C · Линия дня</b> (сторителлинг бренда). Иллюстрация «маршрут дня»: точка 09:00 → записи → точка 19:00 — история «двух якорей» без искажения логотипа. Текст выровнен влево; на Email/Code прогресс «две точки — линия». Плюсы: самый запоминающийся и «свой». Минусы: иллюстрация — новый элемент бренда (решение Tural), дороже (кастомный painter, адаптация под маленькие экраны и длинные AZ-строки).",
  };

  const extra = () => `<fieldset><legend>Вариант</legend>${Object.keys(NAMES).map((k) => `<label><input type="radio" name="vv" value="${k}" ${S.variant === k ? "checked" : ""}> ${NAMES[k]}</label>`).join("")}</fieldset>
    <fieldset><legend>Платформа</legend><label><input type="radio" name="os" value="ios" ${S.os === "ios" ? "checked" : ""}> iOS (Apple + Google + E-poçt)</label><label><input type="radio" name="os" value="android" ${S.os === "android" ? "checked" : ""}> Android (Google + E-poçt)</label></fieldset>
    <div class="note">${NOTES[S.variant]}</div>`;
  const bindExtra = (d) => {
    d.querySelectorAll('input[name="vv"]').forEach((r) => (r.onchange = () => { S.variant = r.value; Proto.go(P.cur.id, P.state); syncUrl(); }));
    d.querySelectorAll('input[name="os"]').forEach((r) => (r.onchange = () => { S.os = r.value; Proto.go(P.cur.id, P.state); syncUrl(); }));
    syncUrl();
  };
  const syncUrl = () => { const u = new URL(location.href); u.searchParams.set("v", S.variant); u.searchParams.set("os", S.os); history.replaceState(null, "", u); };

  const scr = (id, name) => ({ id, name, task: "UI-21", states: [["default", "Основное"]], copy: COPY[id],
    render: () => V[S.variant][id](), bind: (root) => root.querySelectorAll(".appbar [aria-label=Geri]").forEach((b) => b.addEventListener("click", () => Proto.go(id === "code" ? "email" : "signin"))) });
  Proto.start({
    title: "UI-21 · Вход по коду с почты — варианты",
    intro: "3 варианта SignInScreen + EmailEntryScreen + EmailCodeScreen, основное состояние, light/dark. URL: ?screen=signin|email|code&v=a|b|c&os=ios|android&theme=dark|light. Кнопка «E-poçt ilə davam et» и «Kodu göndər» кликабельны.",
    screens: [scr("signin", "SignInScreen"), scr("email", "EmailEntryScreen"), scr("code", "EmailCodeScreen")],
    extra, bindExtra,
  });
})();
