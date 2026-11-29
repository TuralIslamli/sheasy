/* Shared runtime for Sheasy R1 prototypes: icons, formatters, device frame, demo panel, screen/state router. Mock data only. */
(function () {
  "use strict";
  // ---------- icons (Lucide, ISC licence) ----------
  const I = {
    house: '<path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"/><path d="M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    cal: '<path d="M8 2v4"/><path d="M16 2v4"/><rect width="18" height="18" x="3" y="4" rx="2"/><path d="M3 10h18"/>',
    calOff: '<path d="M8 2v4"/><path d="M16 2v4"/><rect width="18" height="18" x="3" y="4" rx="2"/><path d="M3 10h18"/><path d="m14 14-4 4"/><path d="m10 14 4 4"/>',
    users: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>',
    user: '<path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/>',
    cog: '<circle cx="12" cy="12" r="3"/><path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z"/>',
    plus: '<path d="M5 12h14"/><path d="M12 5v14"/>',
    left: '<path d="m15 18-6-6 6-6"/>',
    right: '<path d="m9 18 6-6-6-6"/>',
    down: '<path d="m6 9 6 6 6-6"/>',
    up: '<path d="m18 15-6-6-6 6"/>',
    x: '<path d="M18 6 6 18"/><path d="m6 6 12 12"/>',
    check: '<path d="M20 6 9 17l-5-5"/>',
    checkCircle: '<circle cx="12" cy="12" r="10"/><path d="m9 12 2 2 4-4"/>',
    alert: '<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"/><path d="M12 9v4"/><path d="M12 17h.01"/>',
    info: '<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>',
    phone: '<path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z"/>',
    clock: '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>',
    coffee: '<path d="M10 2v2"/><path d="M14 2v2"/><path d="M16 8a1 1 0 0 1 1 1v8a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1h14a4 4 0 1 1 0 8h-1"/><path d="M6 2v2"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2"/><path d="M12 20v2"/><path d="m4.93 4.93 1.41 1.41"/><path d="m17.66 17.66 1.41 1.41"/><path d="M2 12h2"/><path d="M20 12h2"/><path d="m6.34 17.66-1.41 1.41"/><path d="m19.07 4.93-1.41 1.41"/>',
    moon: '<path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"/>',
    plane: '<path d="M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"/>',
    link: '<path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>',
    copy: '<rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/>',
    share: '<path d="M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8"/><polyline points="16 6 12 2 8 6"/><line x1="12" x2="12" y1="2" y2="15"/>',
    bell: '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.94 1.94 0 0 0 3.4 0"/>',
    bellOff: '<path d="M8.7 3A6 6 0 0 1 18 8a21.3 21.3 0 0 0 .6 5"/><path d="M17 17H3s3-2 3-9a4.67 4.67 0 0 1 .3-1.7"/><path d="M10.3 21a1.94 1.94 0 0 0 3.4 0"/><path d="m2 2 20 20"/>',
    lock: '<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/>',
    eye: '<path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7Z"/><circle cx="12" cy="12" r="3"/>',
    search: '<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>',
    scissors: '<circle cx="6" cy="6" r="3"/><path d="M8.12 8.12 12 12"/><path d="M20 4 8.12 15.88"/><circle cx="6" cy="18" r="3"/><path d="M14.8 14.8 20 20"/>',
    list: '<path d="M8 6h13"/><path d="M8 12h13"/><path d="M8 18h13"/><path d="M3 6h.01"/><path d="M3 12h.01"/><path d="M3 18h.01"/>',
    globe: '<circle cx="12" cy="12" r="10"/><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/><path d="M2 12h20"/>',
    palette: '<circle cx="13.5" cy="6.5" r=".5"/><circle cx="17.5" cy="10.5" r=".5"/><circle cx="8.5" cy="7.5" r=".5"/><circle cx="6.5" cy="12.5" r=".5"/><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.555-2.503 5.555-5.554C21.965 6.012 17.461 2 12 2z"/>',
    file: '<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"/><path d="M14 2v4a2 2 0 0 0 2 2h4"/>',
    shield: '<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/>',
    logout: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" x2="9" y1="12" y2="12"/>',
    trash: '<path d="M3 6h18"/><path d="M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6"/><path d="M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"/>',
    edit: '<path d="M12 20h9"/><path d="M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z"/>',
    more: '<circle cx="12" cy="12" r="1"/><circle cx="12" cy="5" r="1"/><circle cx="12" cy="19" r="1"/>',
    wifiOff: '<path d="M12 20h.01"/><path d="M8.5 16.43a5 5 0 0 1 7 0"/><path d="M2 8.82a15 15 0 0 1 4.17-2.65"/><path d="M10.66 5c4.01-.36 8.14.9 11.34 3.76"/><path d="M16.85 11.25a10 10 0 0 1 2.22 1.68"/><path d="M5 12.86a10 10 0 0 1 5.17-2.69"/><path d="m2 2 20 20"/>',
    refresh: '<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/>',
    wallet: '<path d="M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1"/><path d="M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4"/>',
    clipboard: '<rect width="8" height="4" x="8" y="2" rx="1" ry="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="m9 14 2 2 4-4"/>',
    note: '<path d="M14.5 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7.5L14.5 2z"/><path d="M8 13h8"/><path d="M8 17h5"/>',
    sparkles: '<path d="m12 3-1.9 5.8a2 2 0 0 1-1.3 1.3L3 12l5.8 1.9a2 2 0 0 1 1.3 1.3L12 21l1.9-5.8a2 2 0 0 1 1.3-1.3L21 12l-5.8-1.9a2 2 0 0 1-1.3-1.3Z"/>',
    message: '<path d="M7.9 20A9 9 0 1 0 4 16.1L2 22Z"/>',
    zap: '<path d="M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z"/>',
  };
  const ic = (n) => `<svg viewBox="0 0 24 24" aria-hidden="true">${I[n] || ""}</svg>`;

  // ---------- AZ formatters ----------
  const NB = " ";
  const money = (n) => {
    const [i, f] = Number(n).toFixed(2).split(".");
    const int = i.replace(/\B(?=(\d{3})+(?!\d))/g, NB);
    return (f === "00" ? int : int + "," + f) + NB + "₼";
  };
  const dur = (m) => { const h = Math.floor(m / 60), r = m % 60; return h ? (r ? `${h} saat ${r} dəq` : `${h} saat`) : `${r} dəq`; };
  const MONTHS = ["Yanvar", "Fevral", "Mart", "Aprel", "May", "İyun", "İyul", "Avqust", "Sentyabr", "Oktyabr", "Noyabr", "Dekabr"];
  const MGEN = MONTHS.map((m) => m.toLocaleLowerCase("az"));
  const WD = ["Be", "Ça", "Çə", "Ca", "Cü", "Şə", "Ba"];
  const WDF = ["Bazar ertəsi", "Çərşənbə axşamı", "Çərşənbə", "Cümə axşamı", "Cümə", "Şənbə", "Bazar"];
  const wd = (d) => (d.getDay() + 6) % 7;
  const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
  const dmy = (d) => `${d.getDate()} ${MGEN[d.getMonth()]}`;
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const initials = (n) => n.split(/\s+/).map((p) => p[0]).slice(0, 2).join("").toLocaleUpperCase("az");

  // ---------- frame pieces ----------
  const statusbar = () => `<div class="statusbar"><span>9:41</span><span class="icons" aria-hidden="true"><i style="width:17px;height:11px"></i><i style="width:15px;height:11px"></i><i style="width:25px;height:12px;border-radius:4px"></i></span></div>`;
  const NAV = [["home", "house", "Əsas"], ["cal", "cal", "Təqvim"], null, ["clients", "users", "Müştərilər"], ["settings", "cog", "Ayarlar"]];
  const nav = (active) => `<nav class="nav" aria-label="Əsas naviqasiya">${NAV.map((n) => n === null ? '<span class="gap"></span>' :
    `<a class="item${n[0] === active ? " active" : ""}" href="#" data-nav="${n[0]}" ${n[0] === active ? 'aria-current="page"' : `aria-label="${n[2]}"`}>${ic(n[1])}<span class="t-navLabel" ${n[0] === active ? "" : 'style="visibility:hidden"'}>${n[2]}</span></a>`).join("")}
    <button class="fab" aria-label="SHEASY — yeni qeyd" data-fab>${ic("plus")}</button></nav>`;
  const appbar = (title, opts = {}) => `<div class="appbar">${opts.back === false ? "" : `<button class="iconbtn" aria-label="Geri" data-back>${ic("left")}</button>`}
    <h1 class="t-titleLg ellipsis" ${opts.back === false ? 'style="padding-left:8px"' : ""}>${title}</h1>${opts.right || ""}</div>`;
  const field = (o) => `<div class="${o.cls || ""}">${o.label ? `<label class="label t-labelSm">${o.label}</label>` : ""}
    <div class="input${o.state ? " " + o.state : ""}${o.select ? " select" : ""}" ${o.select ? `role="button" tabindex="0" ${o.attrs || ""}` : ""}>${o.prefix ? `<span class="prefix t-bodyMd">${o.prefix}</span>` : ""}
    ${o.select ? `<span class="t-bodyMd ${o.value ? "" : "muted"} grow ellipsis">${o.value || o.placeholder || ""}</span>` :
      `<input class="t-bodyMd" aria-label="${o.aria || o.label || o.placeholder || ""}" placeholder="${o.placeholder || ""}" value="${o.value ? esc(o.value) : ""}" ${o.disabled ? "disabled" : ""} ${o.attrs || ""}>`}
    ${o.end ? `<span class="end">${o.end}</span>` : ""}</div>
    ${o.error ? `<div class="errmsg t-labelSm">${ic("alert")}<span>${o.error}</span></div>` : o.help ? `<div class="help t-caption">${o.help}</div>` : ""}</div>`;
  const sw = (on, label, sub, attrs = "") => `<button class="switchrow" role="switch" aria-checked="${on}" ${attrs}><span class="grow"><span class="t-labelLg" style="display:block">${label}</span>${sub ? `<span class="t-caption muted">${sub}</span>` : ""}</span><span class="switch${on ? " on" : ""}"></span></button>`;
  const sheet = (title, body, foot, o = {}) => `<div class="scrim" ${o.scrimAttr || ""}></div><div class="sheet${o.full ? " full" : ""}" role="dialog" aria-modal="true" aria-label="${title}">
    <div class="grab" aria-hidden="true"></div><div class="sh-head"><h2 class="t-titleLg">${title}</h2><button class="iconbtn" aria-label="Bağla" data-close>${ic("x")}</button></div>
    <div class="sh-body">${body}</div>${foot ? `<div class="sh-foot">${foot}</div>` : ""}</div>`;
  const dialog = (title, text, acts) => `<div class="scrim top"></div><div class="dialog" role="alertdialog" aria-modal="true" aria-label="${title}">
    <h2 class="t-titleMd">${title}</h2>${text ? `<p class="t-bodyMd muted mt2">${text}</p>` : ""}<div class="acts">${acts}</div></div>`;
  const toast = (text, icon = "checkCircle", cls = "") => `<div class="toast ${cls}" role="status">${ic(icon)}<span class="t-labelMd">${text}</span></div>`;
  const sk = (h, w = "100%", extra = "") => `<div class="sk" style="height:${h}px;width:${w};${extra}"></div>`;
  const wheel = (h, m) => {
    const hrs = Array.from({ length: 24 }, (_, i) => String(i).padStart(2, "0"));
    const mins = ["00", "15", "30", "45"];
    return `<div class="wheel" aria-label="Vaxt seçimi, 15 dəqiqə addımı"><div class="wcol" data-wheel="${h}">${hrs.map((x) => `<div class="${x === h ? "sel" : ""}">${x}</div>`).join("")}</div><span class="colon">:</span>
      <div class="wcol" data-wheel="${m}">${mins.map((x) => `<div class="${x === m ? "sel" : ""}">${x}</div>`).join("")}</div></div>`;
  };
  const errorBlock = (title = "Xəta baş verdi. Yenidən cəhd edin") => `<div class="card empty"><div class="big err">${ic("wifiOff")}</div>
    <div class="t-titleMd">${title}</div><button class="btn secondary sm mt4">${ic("refresh")} Yenidən cəhd et</button></div>`;

  // ---------- router + demo panel ----------
  const P = { screens: [], cur: null, state: null, theme: "dark", S: {} };
  function start(cfg) {
    P.cfg = cfg; P.screens = cfg.screens; P.theme = cfg.defaultTheme || "dark";
    const qs = new URLSearchParams(location.search);
    if (qs.get("theme")) P.theme = qs.get("theme");
    const sid = qs.get("screen") && P.screens.find((s) => s.id === qs.get("screen")) ? qs.get("screen") : P.screens[0].id;
    document.body.innerHTML = `<div class="phone${cfg.kind === "web" ? " web" : ""}" id="phone"></div><aside class="demo" id="demo"></aside>`;
    P.phone = document.getElementById("phone");
    window.__proto = { screens: P.screens.map((s) => ({ id: s.id, states: s.states.map((x) => x[0]) })), go };
    go(sid, qs.get("state"));
  }
  function go(sid, st) {
    const s = P.screens.find((x) => x.id === sid);
    P.cur = s; P.state = st && s.states.some((x) => x[0] === st) ? st : s.states[0][0];
    render();
    renderDemo();
    const u = new URL(location.href);
    u.searchParams.set("screen", sid); u.searchParams.set("state", P.state); u.searchParams.set("theme", P.theme);
    history.replaceState(null, "", u);
  }
  function render() {
    const s = P.cur;
    P.phone.setAttribute("data-theme", P.theme);
    P.phone.className = "phone" + (P.cfg.kind === "web" ? " web" : "") + (s.onGradient ? " on-gradient" : "");
    P.phone.innerHTML = s.render(P.state, P.S, ctx) + (P.cfg.kind === "web" ? "" : '<div class="homebar" aria-hidden="true"></div>');
    P.phone.querySelectorAll("[data-go]").forEach((el) => el.addEventListener("click", (e) => {
      e.preventDefault(); const [a, b] = el.dataset.go.split(":"); if (b === undefined) go(P.cur.id, a); else go(a, b);
    }));
    P.phone.querySelectorAll("[data-nav]").forEach((el) => el.addEventListener("click", (e) => {
      e.preventDefault(); const t = P.cfg.navMap && P.cfg.navMap[el.dataset.nav]; if (t) go(t);
    }));
    P.phone.querySelectorAll("[data-fab]").forEach((el) => el.addEventListener("click", () => { if (P.cfg.fab) go(...P.cfg.fab.split(":")); }));
    P.phone.querySelectorAll(".wcol").forEach((c) => { const sel = c.querySelector(".sel"); if (sel) c.scrollTop = sel.offsetTop - 66; });
    if (s.bind) s.bind(P.phone, P.state, P.S, ctx);
  }
  const ctx = { go: (a, b) => (b === undefined ? go(P.cur.id, a) : go(a, b)), rerender: () => render() };
  function renderDemo() {
    const s = P.cur, d = document.getElementById("demo");
    d.innerHTML = `<h2>${P.cfg.title}</h2>${P.cfg.intro ? `<p>${P.cfg.intro}</p>` : ""}
      <fieldset class="screens"><legend>Экран</legend>${P.screens.map((x) => `<label><input type="radio" name="sc" value="${x.id}" ${x.id === s.id ? "checked" : ""}> ${x.name}${x.task ? ` <span style="color:#6B7280">· ${x.task}</span>` : ""}</label>`).join("")}</fieldset>
      <fieldset><legend>Состояние</legend>${s.states.map(([id, l]) => `<label><input type="radio" name="st" value="${id}" ${id === P.state ? "checked" : ""}> ${l}</label>`).join("")}</fieldset>
      <fieldset><legend>Тема</legend><label><input type="radio" name="th" value="dark" ${P.theme === "dark" ? "checked" : ""}> Tünd (dark)</label><label><input type="radio" name="th" value="light" ${P.theme === "light" ? "checked" : ""}> Açıq (light)</label></fieldset>
      ${P.cfg.extra ? P.cfg.extra() : ""}
      ${s.note ? `<div class="note">${s.note}</div>` : ""}
      ${s.copy ? `<h3>Тексты (AZ — в макете, RU/EN — аннотация)</h3><table><thead><tr><th>AZ</th><th>RU</th><th>EN</th></tr></thead><tbody>${s.copy.map((r) => `<tr><td>${r[0]}</td><td>${r[1]}</td><td>${r[2]}</td></tr>`).join("")}</tbody></table>` : ""}`;
    d.querySelectorAll('input[name="sc"]').forEach((r) => (r.onchange = () => go(r.value)));
    d.querySelectorAll('input[name="st"]').forEach((r) => (r.onchange = () => go(s.id, r.value)));
    d.querySelectorAll('input[name="th"]').forEach((r) => (r.onchange = () => { P.theme = r.value; go(s.id, P.state); }));
    if (P.cfg.bindExtra) P.cfg.bindExtra(d, ctx);
  }

  window.Proto = { ic, money, dur, MONTHS, MGEN, WD, WDF, wd, addDays, dmy, esc, initials, statusbar, nav, appbar, field, sw, sheet, dialog, toast, sk, wheel, errorBlock, start, go, P };
})();
