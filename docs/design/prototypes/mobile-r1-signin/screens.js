/* UI-21 (D-56) sign-in by email code + Google + Apple — variant A «Тихий центр» chosen by Tural (D-88).
   All states of SignInScreen, EmailEntryScreen, EmailCodeScreen. Spec: specs/screens/A2-sign-in.md. Mock data only.
   Rejected variants B / C: ../archive/mobile-r1-signin-variants/. */
(function () {
  "use strict";
  const { ic, appbar, field, P } = Proto;
  const S = P.S;
  S.os = new URLSearchParams(location.search).get("os") || "ios";
  const sb = Proto.statusbar;
  const EMAIL = "aynur@salon.az";

  // ---------- brand + provider artwork (production: official asset files, not these copies) ----------
  const twoAnchors = (size) => `<svg class="logo" width="${size}" height="${size}" viewBox="0 0 1024 1024" role="img" aria-label="Sheasy">
    <defs><linearGradient id="ga" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#1A56DB"/><stop offset="1" stop-color="#3B82F6"/></linearGradient></defs><rect width="1024" height="1024" rx="225" fill="url(#ga)"/>
    <path d="M 720 320 C 720 240, 280 240, 280 460 C 280 540, 720 540, 720 660 C 720 780, 280 780, 280 700" fill="none" stroke="#FFFFFF" stroke-width="88" stroke-linecap="round" stroke-linejoin="round"/>
    <circle cx="720" cy="320" r="68" fill="#FFFFFF"/><circle cx="280" cy="700" r="68" fill="#FFFFFF"/></svg>`;
  const APPLE = `<svg viewBox="0 0 814 1000" aria-hidden="true"><path fill="currentColor" d="M788.1 340.9c-5.8 4.5-108.2 62.2-108.2 190.5 0 148.4 130.3 200.9 134.2 202.2-.6 3.2-20.7 71.9-68.7 141.9-42.8 61.6-87.5 123.1-155.5 123.1s-85.5-39.5-164-39.5c-76.5 0-103.7 40.8-165.9 40.8s-105.6-57-155.5-127C46.7 790.7 0 663 0 541.8c0-194.4 126.4-297.5 250.8-297.5 66.1 0 121.2 43.4 162.7 43.4 39.5 0 101.1-46 176.3-46 28.5 0 130.9 2.6 198.3 99.2zm-234-181.5c31.1-36.9 53.1-88.1 53.1-139.3 0-7.1-.6-14.3-1.9-20.1-50.6 1.9-110.8 33.7-147.1 75.8-28.5 32.4-55.1 83.6-55.1 135.5 0 7.8 1.3 15.6 1.9 18.1 3.2.6 8.4 1.3 13.6 1.3 45.4 0 102.5-30.4 135.5-71.3z"/></svg>`;
  const GOOGLE = `<svg viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/></svg>`;
  const MAIL = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect width="20" height="16" x="2" y="4" rx="2"/><path d="m22 7-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 7"/></svg>';

  // ---------- pieces ----------
  // o: { disabled, busy: "apple"|"google"|"email", focus: "email" }
  const buttons = (o = {}) => {
    const b = (k, art, t, extra = "") => `<button class="sbtn ${k}${o.busy === k ? " busy" : ""}${o.focus === k ? " focus" : ""}" ${(o.disabled || (o.busy && o.busy !== k)) ? "disabled" : ""} ${o.busy === k ? 'aria-busy="true"' : ""} ${extra}><span class="gl">${art}</span><span>${t}</span></button>`;
    return `<div class="sbtns">${S.os === "ios" ? b("apple", APPLE, "Apple ilə davam et", 'data-go="sheet"') : ""}${b("google", GOOGLE, "Google ilə davam et", 'data-go="sheet"')}${b("email", MAIL, "E-poçt ilə davam et", 'data-go="email:filled"')}</div>`;
  };
  const legal = (loading) => loading ? `<div class="legal" role="status" aria-label="Yüklənir"><div class="spinner"></div></div>`
    : `<p class="legal t-bodySm">Davam etməklə <a href="#" class="linkbtn">İstifadə şərtləri</a> və <a href="#" class="linkbtn">Məxfilik siyasəti</a> ilə razılaşırsınız</p>`;
  const banner = (kind, icon, text, extra = "") => `<div class="banner ${kind} signin-banner" role="alert">${ic(icon)}<span class="grow"><span class="t-bodySm">${text}</span>${extra}</span></div>`;
  const retryIn = (t) => `<span class="t-labelSmStrong countdown">${t} sonra yenidən cəhd edin</span>`;
  const back = (to) => appbar("", { right: "" }).replace("data-back", `data-go="${to}"`);

  // ---------- SignInScreen ----------
  function signin(st) {
    const o = {}; let top = "";
    if (st === "legal_loading") o.disabled = true;
    if (st === "legal_error") { o.disabled = true; top = banner("err", "wifiOff", "İnternet bağlantısı yoxdur", `<button class="btn secondary sm mt1" data-go="default">${ic("refresh")} Yenidən cəhd et</button>`); }
    if (st === "signing") o.busy = "google";
    if (st === "social_failed") top = banner("err", "alert", "Giriş alınmadı. Yenidən cəhd edin");
    if (st === "email_unverified") { top = banner("err", "alert", "Bu hesabın e-poçtu təsdiqlənməyib. E-poçt ilə daxil olun"); o.focus = "email"; }
    if (st === "rate_limited") { o.disabled = true; top = banner("err", "clock", "Çox sayda sorğu. Sonra yenidən cəhd edin", retryIn("0:42")); }
    if (st === "legal_version") top = banner("", "info", "Şərtlər yeniləndi. Zəhmət olmasa yenidən baxın");
    const sheet = st === "sheet" ? `<div class="scrim" data-go="default"></div><div class="syssheet" aria-label="Sistem pəncərəsi (mock)"><div class="row"><span style="width:28px;height:28px;display:grid;place-items:center">${S.os === "ios" ? APPLE.replace("<svg", '<svg style="width:22px;height:26px;stroke:none"') : GOOGLE.replace("<svg", '<svg style="width:24px;height:24px;stroke:none"')}</span><span class="ph grow" style="margin:0"></span></div>
      <div class="ph"></div><div class="ph" style="width:70%"></div><div class="ph" style="height:52px;border-radius:14px;margin-top:20px"></div></div>` : "";
    return `${sb()}<div class="va"><div class="hero">${twoAnchors(80)}<div class="wm">sheasy</div><p class="t-bodyMd muted">Siz — peşəkar. Qalanı bizdə.</p></div>${top}${buttons(o)}${legal(st === "legal_loading")}</div>${sheet}`;
  }

  // ---------- EmailEntryScreen ----------
  function email(st) {
    let top = "", btn = `<button class="btn block" data-go="code:default">Kodu göndər</button>`;
    const f = { label: "E-poçt", value: EMAIL, state: "focus", attrs: 'type="email" autocomplete="email" inputmode="email"' };
    const off = `<button class="btn block" disabled>Kodu göndər</button>`;
    if (st === "empty") { f.value = ""; f.placeholder = "ad@nümunə.az"; btn = off; }
    if (st === "invalid") { f.value = "aynur@"; f.state = "err"; f.error = "E-poçt ünvanı düzgün deyil"; btn = off; }
    if (st === "sending") { f.state = ""; f.disabled = true; btn = `<button class="btn block loading" aria-busy="true">Kodu göndər</button>`; }
    if (st === "sign_in_required") { top = banner("info", "info", "Bu e-poçtla hesab artıq var. E-poçt ilə daxil olun"); f.state = ""; }
    if (st === "send_limit") { top = banner("err", "clock", "Çox sayda kod istənilib. Bir az sonra yenidən cəhd edin", retryIn("41:20")); f.state = ""; btn = off; }
    if (st === "rate_limited") { top = banner("err", "clock", "Çox sayda sorğu. Sonra yenidən cəhd edin", retryIn("0:42")); f.state = ""; btn = off; }
    if (st === "send_failed") { top = banner("err", "alert", "Məktubu göndərmək alınmadı. Yenidən cəhd edin"); f.state = ""; }
    if (st === "attempts") { top = banner("err", "lock", "Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin", retryIn("9:59")); f.state = ""; btn = off; }
    return `${sb()}<div class="flow"><div class="content">${back("signin:default")}<h1 class="t-titleXl">E-poçtunuzu daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px">Təsdiq kodunu bu ünvana göndərəcəyik</p>${top}${field(f)}</div>${btn}</div>`;
  }

  // ---------- EmailCodeScreen ----------
  function code(st) {
    const digits = { default: ["4", "7", "", "", "", ""], verifying: ["4", "7", "1", "0", "9", "2"], invalid: ["0", "0", "0", "0", "0", "0"] }[st] || ["", "", "", "", "", ""];
    const focusAt = st === "default" ? 2 : -1;
    const cls = st === "invalid" ? " err shake" : st === "attempts" || st === "verifying" ? " locked" : "";
    const cells = `<div class="cells${cls}" role="group" aria-label="6 rəqəmli kod">${digits.map((d, i) => `<div class="cell${i === focusAt ? " focus" : ""}"><span class="t-titleLg">${d}</span></div>`).join("")}</div>`;
    let below = "";
    if (st === "verifying") below = `<div class="verifying" role="status" aria-label="Yoxlanılır"><div class="spinner"></div></div>`;
    if (st === "invalid") below = `<div class="errmsg t-labelSm" role="alert">${ic("alert")}<span>Kod yanlışdır. 2 cəhd qaldı</span></div>`;
    if (st === "expired") below = `<div class="errmsg t-labelSm" role="alert">${ic("alert")}<span>Kodun vaxtı bitib. Yenidən göndərin</span></div>`;
    if (st === "attempts") below = `<div class="errmsg t-labelSm" role="alert">${ic("lock")}<span>Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin<br><span class="countdown">9:59</span></span></div>`;
    const spam = `<p class="t-bodySm muted mt4">Məktub gəlmədi? «Spam» qovluğunu yoxlayın</p>`;
    let resend = "";
    if (["default", "verifying", "invalid"].includes(st)) resend = `<p class="t-bodySm muted mt2 countdown">42 san sonra yenidən göndərmək olar</p>`;
    if (["expired", "resend"].includes(st)) resend = `<button class="btn ghost mt1" style="padding-left:0" data-go="default">Kodu yenidən göndər</button>`;
    if (st === "resending") resend = `<button class="btn ghost mt1 loading" style="padding-left:0;width:180px" aria-busy="true">Kodu yenidən göndər</button>`;
    return `${sb()}<div class="flow"><div class="content">${back("email:filled")}<h1 class="t-titleXl">Kodu daxil edin</h1>
      <p class="t-bodyMd muted mt2" style="margin-bottom:24px"><span class="email-strong">${EMAIL}</span> ünvanına göndərilən 6 rəqəmli kodu daxil edin</p>${cells}${below}${st === "attempts" ? "" : spam}${resend}</div>
      <button class="btn ghost block" data-go="email:filled">E-poçtu dəyiş</button></div>`;
  }

  // ---------- copy (AZ in the mock, RU/EN annotation) ----------
  const COPY = {
    signin: [["Siz — peşəkar. Qalanı bizdə. · auth_slogan (новый)", "Вы — профессионал. Остальное — на нас.", "You're the pro. We handle the rest."],
      ["Apple ilə davam et", "Продолжить с Apple", "Continue with Apple"], ["Google ilə davam et", "Продолжить с Google", "Continue with Google"], ["E-poçt ilə davam et", "Продолжить с e-mail", "Continue with email"],
      ["Davam etməklə {İstifadə şərtləri} və {Məxfilik siyasəti} ilə razılaşırsınız", "Продолжая, вы принимаете {Условия использования} и {Политику конфиденциальности}", "By continuing, you accept the {Terms of Use} and {Privacy Policy}"],
      ["İnternet bağlantısı yoxdur · Yenidən cəhd et", "Нет подключения к интернету · Повторить", "No internet connection · Try again"], ["Giriş alınmadı. Yenidən cəhd edin", "Не удалось войти. Попробуйте снова", "Sign-in failed. Try again"],
      ["Bu hesabın e-poçtu təsdiqlənməyib. E-poçt ilə daxil olun", "E-mail этого аккаунта не подтверждён. Войдите через e-mail", "This account's email is not verified. Continue with email"],
      ["Çox sayda sorğu. Sonra yenidən cəhd edin", "Слишком много запросов. Попробуйте позже", "Too many requests. Try again later"], ["{time} sonra yenidən cəhd edin · retry_in (новый)", "Повторите через {time}", "Try again in {time}"],
      ["Şərtlər yeniləndi. Zəhmət olmasa yenidən baxın", "Условия обновились. Пожалуйста, ознакомьтесь снова", "The terms have been updated. Please review them again"]],
    email: [["E-poçtunuzu daxil edin", "Введите e-mail", "Enter your email"], ["Təsdiq kodunu bu ünvana göndərəcəyik", "Мы отправим код подтверждения на этот адрес", "We will send a verification code to this address"],
      ["E-poçt · email_label (новый)", "E-mail", "Email"], ["ad@nümunə.az · email_placeholder (новый)", "имя@пример.az", "name@example.az"], ["Kodu göndər", "Отправить код", "Send code"],
      ["E-poçt ünvanı düzgün deyil", "Неверный адрес e-mail", "The email address is not valid"], ["Bu e-poçtla hesab artıq var. E-poçt ilə daxil olun", "Аккаунт с этим e-mail уже есть. Войдите через e-mail", "An account with this email already exists. Continue with email"],
      ["Çox sayda kod istənilib. Bir az sonra yenidən cəhd edin", "Запрошено слишком много кодов. Попробуйте позже", "Too many codes requested. Try again later"], ["Məktubu göndərmək alınmadı. Yenidən cəhd edin", "Не удалось отправить письмо. Попробуйте снова", "We could not send the email. Try again"],
      ["Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin", "Слишком много попыток. Повторите через 10 минут", "Too many attempts. Try again in 10 minutes"]],
    code: [["Kodu daxil edin", "Введите код", "Enter the code"], ["{email} ünvanına göndərilən 6 rəqəmli kodu daxil edin", "Введите 6-значный код, отправленный на {email}", "Enter the 6-digit code sent to {email}"],
      ["Məktub gəlmədi? «Spam» qovluğunu yoxlayın", "Письма нет? Проверьте папку «Спам»", "No email? Check your Spam folder"], ["{seconds} san sonra yenidən göndərmək olar", "Повторно можно через {seconds} с", "You can resend in {seconds} s"],
      ["Kodu yenidən göndər", "Отправить код снова", "Resend code"], ["E-poçtu dəyiş", "Изменить e-mail", "Change email"],
      ["Kod yanlışdır. {count} cəhd qaldı · err_otp_attempts_left (новый)", "Неверный код. Осталось попыток: {count}", "Incorrect code. {count} attempts left"],
      ["Kodun vaxtı bitib. Yenidən göndərin", "Срок действия кода истёк. Отправьте снова", "The code has expired. Send again"], ["Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin", "Слишком много попыток. Повторите через 10 минут", "Too many attempts. Try again in 10 minutes"]],
  };

  const extra = () => `<fieldset><legend>Платформа</legend><label><input type="radio" name="os" value="ios" ${S.os === "ios" ? "checked" : ""}> iOS (Apple + Google + E-poçt)</label><label><input type="radio" name="os" value="android" ${S.os === "android" ? "checked" : ""}> Android (Google + E-poçt)</label></fieldset>
    <div class="note">Кнопки Google и Apple появятся в приложении после AUTH-02 (D-89). До этого — только «E-poçt ilə davam et».</div>`;
  const syncUrl = () => { const u = new URL(location.href); u.searchParams.set("os", S.os); history.replaceState(null, "", u); };
  const bindExtra = (d) => { d.querySelectorAll('input[name="os"]').forEach((r) => (r.onchange = () => { S.os = r.value; Proto.go(P.cur.id, P.state); })); syncUrl(); };

  Proto.start({
    title: "UI-21 · Вход по коду с почты (вариант A, D-88)",
    intro: "Все состояния SignInScreen, EmailEntryScreen, EmailCodeScreen. Спека: specs/screens/A2-sign-in.md. URL: ?screen=signin|email|code&state=…&os=ios|android&theme=dark|light. Кнопки кликабельны.",
    screens: [
      { id: "signin", name: "SignInScreen", task: "UI-21", render: signin, copy: COPY.signin,
        states: [["default", "Основное"], ["legal_loading", "Загрузка юр. версий"], ["legal_error", "Юр. версии: ошибка"], ["sheet", "Окно провайдера (система)"], ["signing", "Идёт вход (Google)"],
          ["social_failed", "err_social_failed"], ["email_unverified", "err_social_email_unverified"], ["rate_limited", "err_rate_limited + отсчёт"], ["legal_version", "err_legal_version"]],
        note: "Окно провайдера — системный UI Apple / Google, нарисован схематично. Отмена в нём → возврат без ошибки. 409 EMAIL_SIGN_IN_REQUIRED → сразу EmailEntryScreen (состояние «Из соцвхода»)." },
      { id: "email", name: "EmailEntryScreen", task: "UI-21", render: email, copy: COPY.email,
        states: [["filled", "Предзаполнено (последняя почта)"], ["empty", "Пусто"], ["invalid", "Неверный формат"], ["sending", "Отправка"], ["sign_in_required", "Из соцвхода: err_email_sign_in_required"],
          ["send_limit", "err_otp_send_limit + отсчёт"], ["rate_limited", "err_rate_limited + отсчёт"], ["send_failed", "err_email_send_failed"], ["attempts", "Блокировка 10:00 (OTP_ATTEMPTS_EXCEEDED)"]] },
      { id: "code", name: "EmailCodeScreen", task: "UI-21", render: code, copy: COPY.code,
        states: [["default", "Ввод + отсчёт 42 с"], ["verifying", "Проверка"], ["invalid", "Неверный код (тряска)"], ["expired", "Код истёк"], ["attempts", "Блокировка 10:00"], ["resend", "Можно отправить снова"], ["resending", "Повторная отправка"]],
        note: "Тряска 400 мс, затем клетки очищаются и фокус на первой. При «уменьшить движение» — без тряски. LEGAL_VERSION_MISMATCH → SignInScreen с err_legal_version." },
    ],
    extra, bindExtra,
  });
})();
