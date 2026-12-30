/* The booking page with the fixes of 30.12.2026. Mock data. ?view=&lang=&theme=&name=&ts= shows the page itself, without them the demo. */
(() => {
  const q = new URLSearchParams(location.search), NB = "\u00a0", S = "\u00ad";
  const VIEWS = { form: "Шаг 3", empty: "Шаг 3, пусто", error: "Ошибка номера", sending: "Отправка", policy: "Политика открыта", step2: "Шаг 2", step1: "Шаг 1", legal: "Отдельная страница политики" };
  const NAMES = ["Audit Test", "Gülnarə Məhəmmədəliyeva", "beauty_studio_baku_center", "Gülnarə Məhəmmədəliyeva-Hacıbəyova Manikür və Pedikür Studio"];
  if (!q.get("view")) return demo();

  const lang = q.get("lang") || "az", view = q.get("view"), name = q.get("name") || NAMES[1], k = q.get("ts") || 1;
  const lw = (t) => `<span class="lw">${t}</span>`;
  const T = {
    az: { step: "Addım", back: "Geri", change: "Dəyiş", det: "Məlumatlarınız", nm: "Adınız", ph: "Telefon nömrəsi", date: `22${NB}sentyabr, çərşənbə axşamı${NB}· 09:00`, dur: `1${NB}saat 30${NB}dəq`, cta: "Qeydiyyatı təsdiqlə", hint: "Adınızı yazın", err: "Nömrə düzgün deyil. Rəqəmləri yoxlayın", cont: "Davam et", time: "Vaxt seçin", serv: "Xidmət seçin", foot: "Online qeyd: Sheasy", close: "Bağla", ver: "Versiya: 01.12.2026", pol: "Məxfilik siyasəti",
      line: (a) => `Qeydiyyatı təsdiqləməklə ${a("Məxfilik siyasəti")} ilə razılaşırsınız` },
    ru: { step: "Шаг", back: "Назад", change: "Изменить", det: "Ваши данные", nm: "Ваше имя", ph: "Номер телефона", date: `вторник, 22${NB}сентября${NB}· 09:00`, dur: `1${NB}ч 30${NB}мин`, cta: "Подтвердить запись", hint: "Введите имя", err: "Неверный номер. Проверьте цифры", cont: "Продолжить", time: "Выберите время", serv: "Выберите услугу", foot: "Онлайн-запись: Sheasy", close: "Закрыть", ver: "Версия: 01.12.2026", pol: `Политика ${lw(`конфиденци${S}альности`)}`,
      line: (a) => `Подтверждая запись, вы соглашаетесь с ${a(`Политикой ${lw(`конфиденци${S}альности`)}`)}` },
    en: { step: "Step", back: "Back", change: "Change", det: "Your details", nm: "Your name", ph: "Phone number", date: `Tuesday, September${NB}22${NB}· 09:00`, dur: `1${NB}h 30${NB}min`, cta: "Confirm booking", hint: "Enter your name", err: "The number is not valid. Check the digits", cont: "Continue", time: "Choose a time", serv: "Choose a service", foot: "Online booking: Sheasy", close: "Close", ver: "Version: 01.12.2026", pol: "Privacy Policy",
      line: (a) => `By confirming the booking, you agree to the ${a("Privacy Policy")}` },
  }[lang];
  document.documentElement.lang = lang; document.documentElement.dataset.theme = q.get("theme") || "light"; document.body.style.setProperty("--k", k);
  const ic = (d, s = 20) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
  const X = '<path d="M18 6 6 18"/><path d="m6 6 12 12"/>', INFO = '<circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/>';
  const sw = `<div class="sw" role="group">${["az", "ru", "en"].map((l) => `<button lang="${l}" data-lang="${l}" aria-pressed="${l === lang}">${l.toUpperCase()}</button>`).join("")}</div>`;
  const ini = name.split(/[\s_-]+/).slice(0, 2).map((x) => x[0]).join("").toLocaleUpperCase("az");
  const top = `<div class="top"><span class="word">Sheasy</span>${sw}</div>`;
  const hd = (n) => `<header class="hd"><div class="row"><button class="back" aria-label="${T.back}">${ic('<path d="m15 18-6-6 6-6"/>')}</button><span class="av"><i><b>${ini}</b></i></span>
    <span class="nm"><bdi class="sm b6">${name}</bdi><span class="xs sec nw">${T.step} ${n} / 3</span></span><div class="sww">${sw}</div></div>
    <div class="bars" aria-hidden="true">${[1, 2, 3].map((i) => `<i class="${i <= n ? "on" : ""}"></i>`).join("")}</div></header>`;
  const sum = `<div class="sum sm"><span>${T.date}</span><b>45${NB}₼</b></div>`;
  const link = (off) => (t) => `<a href="#policy" data-policy ${off ? 'aria-disabled="true"' : ""}>${t}</a>`;
  const foot = `<footer class="foot xs"><div>${T.foot}</div><a href="#policy" data-policy>${T.pol}</a></footer>`;
  const body = POLICY[lang].map((x) => (x.startsWith("## ") ? `<h3>${x.slice(3)}</h3>` : x.startsWith("- ") ? `<li>${x.slice(2).replace(/</g, "&lt;")}</li>` : `<p>${x.replace(/</g, "&lt;")}</p>`)).join("");
  const empty = view === "empty", bad = view === "error", send = view === "sending";
  const form = `<main class="${send ? "sending" : ""}">${hd(3)}<div class="chip"><span><span class="b6" style="font-size:calc(15px * var(--k))">Klassik manikür və gel-lak${NB}· 45${NB}₼</span><br><span class="s13">${T.date}${NB}· ${T.dur}</span></span><button class="sm b6">${T.change}</button></div>
    <h2 class="b7" style="margin-top:20px">${T.det}</h2>
    <label class="lab xs" for="n">${T.nm}</label><div class="fld"><input id="n" autocomplete="off" value="${empty ? "" : "Leyla"}" ${send ? "disabled" : ""}></div>
    <label class="lab xs" for="p">${T.ph}</label><div class="fld ${bad ? "bad" : ""}"><span class="cc">+994</span><input id="p" inputmode="tel" autocomplete="off" placeholder="50 123-45-67" value="${empty ? "" : bad ? "50 123-45-6" : "50 123-45-67"}" ${send ? "disabled" : ""}></div>${bad ? `<p class="err xs" role="alert">${T.err}</p>` : ""}
    <div class="gap"></div><div class="bar">${sum}<button class="cta" aria-describedby="c" ${empty || bad ? "disabled" : ""}>${send ? '<i class="spin"></i>' : T.cta}</button>
    ${empty || bad ? `<p class="hint xs">${ic(INFO, 14)}<span>${empty ? T.hint : T.err}</span></p>` : ""}<p class="consent" id="c">${T.line(link(send))}</p></div></main>`;
  const step2 = `<main>${hd(2)}<h2 class="b7" style="margin-top:16px">${T.time}</h2><div class="slots">${["09:00", "09:30", "10:00", "11:30", "12:00", "13:30", "14:00", "16:30", "17:00", "18:30"].map((t, i) => `<button aria-pressed="${!i}">${t}</button>`).join("")}</div><div class="gap"></div><div class="bar">${sum}<button class="cta">${T.cont}</button></div></main>`;
  const step1 = `<main class="flow">${top}<h1 style="margin-top:12px"><bdi>${name}</bdi></h1><h2 class="b7" style="margin-top:20px">${T.serv}</h2>${["Klassik manikür və gel-lak", "Pedikür"].map((x) => `<div class="card"><span class="b6">${x}<br><span class="s13 sec">${T.dur}</span></span><b class="nw">45${NB}₼</b></div>`).join("")}${foot}</main>`;
  const legal = `<main class="flow">${top}<h1 class="b7" style="margin-top:12px">${T.pol}</h1><p class="xs sec" style="margin-top:4px">${T.ver}</p><div class="pt" style="padding:0;overflow:visible">${body}</div></main>`;
  document.body.innerHTML = { step1, step2, legal }[view] || form;
  document.body.insertAdjacentHTML("beforeend", `<dialog aria-labelledby="pt"><div class="ph"><h2 id="pt">${T.pol}</h2><button class="close">${ic(X, 18)}${T.close}</button></div><div class="pt" tabindex="0" role="region" aria-labelledby="pt"><p class="xs sec" style="margin:0">${T.ver}</p>${body}</div></dialog>`);
  const d = document.querySelector("dialog"), open = () => { d.showModal(); document.documentElement.style.overflow = "hidden"; d.querySelector(".pt").scrollTop = 0; };
  d.addEventListener("close", () => (document.documentElement.style.overflow = ""));
  document.addEventListener("click", (e) => {
    const l = e.target.closest("[data-lang]"), a = e.target.closest("[data-policy]"), f = e.target.closest(".fld");
    if (a) { e.preventDefault(); if (!a.hasAttribute("aria-disabled")) open(); }
    if (e.target === d || e.target.closest(".close")) d.close();
    if (f) f.querySelector("input").focus();
    if (l) { q.set("lang", l.dataset.lang); location.search = q; }
  });
  if (view === "policy") open();
  if (q.get("focus")) document.getElementById(q.get("focus")).focus();

  function demo() {
    document.body.className = "d";
    const P = { view: "form", lang: "az", theme: "light", size: "375x664", name: NAMES[1], ts: "1" };
    const O = [["view", "Экран", Object.entries(VIEWS)], ["size", "Окно", [["375x664", "375"], ["320x568", "320"], ["393x700", "393"], ["430x780", "430"], ["262x440", "262 («aA» 150 %)"], ["197x330", "197 («aA» 200 %)"], ["1000x760", "Компьютер"]]], ["ts", "Текст", [["1", "100 %"], ["1.5", "150 %"], ["2", "200 %"]]], ["lang", "Язык", [["az", "AZ"], ["ru", "RU"], ["en", "EN"]]], ["theme", "Тема", [["light", "Светлая"], ["dark", "Тёмная"]]], ["name", "Мастер", NAMES.map((n) => [n, n])]];
    const draw = () => {
      const [w, h] = P.size.split("x"), u = new URLSearchParams({ ...P }); u.delete("size");
      document.body.innerHTML = `<div class="demo"><h1>Страница записи: правки 30.12.2026</h1><p>FB-20 политика поверх страницы, FB-21 строка согласия, TECH-188 узкое окно, TECH-189 поля. Страница в рамке живая: нажмите «Məxfilik siyasəti» под кнопкой. Данные придуманы.</p>
        ${O.map(([k, l, v]) => `<div class="o" role="group" aria-label="${l}"><b>${l}</b>${v.map(([x, t]) => `<button data-o="${k}" data-v="${x}" aria-pressed="${P[k] === x}">${t}</button>`).join("")}</div>`).join("")}<iframe title="Страница записи" width="${w}" height="${h}" src="?${u}"></iframe></div>`;
    };
    document.addEventListener("click", (e) => { const b = e.target.closest("[data-o]"); if (b) { P[b.dataset.o] = b.dataset.v; draw(); } }); draw();
  }
})();
