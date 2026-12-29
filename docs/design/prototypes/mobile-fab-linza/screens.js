/* FB-16: the central «+» button on the bottom bar, only the states that exist in the app code. Mock data. Hold the button to press it. */
(function () {
  "use strict";
  const { ic, money, initials } = Proto;
  const MIC = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 19v3"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><rect x="9" y="2" width="6" height="13" rx="3"/></svg>'; // Lucide mic
  const inner = (plan) => ["ring", "groove", "lens", "reflection", "gloss"].map((l) => `<i class="${l}"></i>`).join("") + (plan === "pro" ? MIC : ic("plus"));
  const cls = (st) => `fab linza ${st.startsWith("pro") ? "pro" : "free"}${st.endsWith("pressed") ? " pressed" : ""}`;
  const button = (st) => `<button class="${cls(st)}" aria-label="Yeni qeyd">${inner(st.startsWith("pro") ? "pro" : "free")}</button>`;
  const nav = (st, tab = "home") => Proto.nav(tab).replace(/<button class="fab"[^>]*>.*?<\/button>/s, button(st));
  const LIST = [["Günay Rzayeva", "Manikür + gel-lak", "12:00 – 13:30"], ["Səbinə Quliyeva", "Manikür", "16:00 – 16:45"], ["Nigar Əliyeva", "Pedikür", "17:00 – 18:00"], ["Leyla Həsənova", "Manikür + gel-lak", "18:15 – 19:45"]];
  const card = ([n, s, t]) => `<div class="card row mt3" style="align-items:flex-start"><span class="avatar">${initials(n)}</span><span class="col grow"><span class="t-titleSm ellipsis">${n}</span><span class="t-bodyMd muted">${s}</span><span class="t-labelSm accent mt1">${t}</span></span></div>`;
  const tile = (i, l, v) => `<div class="card grow"><span class="plate">${ic(i)}</span><div class="t-labelSm muted mt3">${l}</div><div class="t-titleXl">${v}</div></div>`;
  const home = (w) => (st) => `${Proto.statusbar()}<div class="scroll ${w}"><div class="row" style="min-height:64px;margin-top:4px"><span class="avatar">AM</span><span class="col grow"><span class="t-labelSm muted">Sabahınız xeyir,</span><span class="t-titleLg">Aynur M.</span></span></div>
    <div class="section"><h2 class="t-labelLg muted">Bu gün</h2><div class="row mt3" style="align-items:stretch">${tile("clipboard", "Qeydlər", 5)}${tile("wallet", "Məbləğ", money(60))}</div></div>
    <div class="section"><h2 class="t-labelLg muted">Gözləyən qeydlər</h2>${LIST.map(card).join("")}</div></div>${nav(st)}`;
  const sheet3 = (st) => { const p = st === "pro" ? "pro" : ""; return `<div class="sheet3"><div class="big t-labelLg" style="margin-bottom:8px"><span>Adi</span><span>Basılıb</span></div>
    <div class="big" aria-hidden="true">${[p || "default", p ? "pro-pressed" : "pressed"].map((s) => `<div class="z">${button(s).replace(/button/g, "span")}</div>`).join("")}</div><div class="bar">${nav(p || "default")}</div></div>`; };
  // TECH-121: the Clients tab, its label is the one the home indicator covers today
  const CL = [["Aysel Məmmədova", 4], ["Günay Rzayeva", 7], ["Könül Rəhimova", 2], ["Leyla Həsənova", 5], ["Lalə Əhmədova", 1], ["Nigar Əliyeva", 9], ["Səbinə Quliyeva", 3], ["Sevinc Babayeva", 6], ["Türkan İsmayılova", 2], ["Zəhra Hüseynova", 8]];
  const row = ([n, v]) => `<div class="card row mt3"><span class="avatar">${initials(n)}</span><span class="col grow"><span class="t-titleSm ellipsis">${n}</span><span class="t-bodyMd muted">${v} vizit</span></span></div>`;
  const SYS = '<div class="sysnav" aria-hidden="true"><svg viewBox="0 0 18 18"><path d="M13 3 5 9l8 6z"/></svg><svg viewBox="0 0 18 18"><circle cx="9" cy="9" r="6"/></svg><svg viewBox="0 0 18 18"><rect x="4" y="4" width="10" height="10"/></svg></div>';
  const inset = (n) => (st) => `${Proto.statusbar()}<div class="scroll ins ins${n}${st === "before" ? " old" : ""}" data-end="${st === "end" ? 1 : ""}"><h1 class="t-titleXl mt3">Müştərilər</h1>${CL.map(row).join("")}</div>${st === "message" ? Proto.toast("Yadda saxlanıldı") : ""}${nav("default", "clients")}${n === 48 ? SYS : ""}`;
  const bind = (root) => { root.querySelectorAll('[data-end="1"]').forEach((e) => { e.scrollTop = e.scrollHeight; }); root.querySelectorAll("button.linza").forEach((b) => {
    b.addEventListener("pointerdown", () => b.classList.add("pressed"));
    ["pointerup", "pointerleave", "pointercancel"].forEach((e) => b.addEventListener(e, () => b.classList.remove("pressed")));
  }); };
  const states = [["default", "Обычная"], ["pressed", "Нажатая"], ["pro", "Pro, обычная (предварительно)"], ["pro-pressed", "Pro, нажатая (предварительно)"]];
  Proto.start({ title: "FB-16 · Кнопка «+» «Linza»", intro: "Выбор Tural 23.12.2026: светлая тема с оправой, тёмная без оправы («Çərçivəsiz»). Нажмите и держите кнопку. Спецификация: <code>specs/screens/C-bottom-bar-fab.md</code>.", navMap: {},
    screens: [{ id: "w390", name: "Главная, ширина 390", states, render: home("w390"), bind }, { id: "w320", name: "Главная, ширина 320", states, render: home("w320"), bind },
      { id: "x3", name: "Крупно ×3 и панель", states: [["default", "Free"], ["pro", "Pro (предварительно)"]], render: sheet3, bind },
      { id: "inset34", name: "TECH-121 · iPhone, отступ 34", states: [["after", "Как будет"], ["before", "Как сейчас"], ["message", "Сообщение внизу"], ["end", "Конец списка"]], render: inset(34), bind },
      { id: "inset0", name: "TECH-121 · отступ 0", states: [["after", "Без изменений"], ["message", "Сообщение внизу"], ["end", "Конец списка"]], render: inset(0), bind },
      { id: "inset24", name: "TECH-121 · Android, жесты (пример 24)", states: [["after", "Как будет"]], render: inset(24), bind },
      { id: "inset48", name: "TECH-121 · Android, три кнопки (пример 48)", states: [["after", "Как будет"]], render: inset(48), bind }] });
})();
