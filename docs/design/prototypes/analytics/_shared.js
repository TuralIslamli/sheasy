/* UI-03 Analytics prototype logic. Mock data only. VARIANT = "A" | "B" | "C". */
(function () {
  "use strict";

  // ---------- locale (AZ) ----------
  const TODAY = new Date(2026, 10, 28); // 28 noyabr 2026, şənbə (Asia/Baku)
  const MONTHS = ["Yanvar", "Fevral", "Mart", "Aprel", "May", "İyun", "İyul", "Avqust", "Sentyabr", "Oktyabr", "Noyabr", "Dekabr"];
  const MONTHS_GEN = MONTHS.map((m) => m.toLocaleLowerCase("az"));
  const MON_SHORT = ["yan", "fev", "mar", "apr", "may", "iyn", "iyl", "avq", "sen", "okt", "noy", "dek"];
  const WD_SHORT = ["Be", "Ça", "Çə", "Ca", "Cü", "Şə", "Ba"]; // Mon..Sun, as in Calendar (cal_weekday_short)
  const WD_FULL = ["bazar ertəsi", "çərşənbə axşamı", "çərşənbə", "cümə axşamı", "cümə", "şənbə", "bazar"];
  const NB = " ";
  const fmt = (n) => String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, NB) + NB + "₼";
  const pad = (n) => String(n).padStart(2, "0");
  const wd = (d) => (d.getDay() + 6) % 7;
  const addDays = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);
  const key = (d) => d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate();
  const same = (a, b) => key(a) === key(b);

  // ---------- deterministic mock data ----------
  function hash(n) {
    n = (n ^ 61) ^ (n >>> 16); n = n + (n << 3); n = n ^ (n >>> 4);
    n = Math.imul(n, 0x27d4eb2d); n = n ^ (n >>> 15);
    return (n >>> 0) / 4294967296;
  }
  const r5 = (x) => Math.round(x / 5) * 5;
  function rawDay(d) {
    if (d > TODAY) return 0;            // future
    if (wd(d) === 6) return 0;          // bazar — day off
    const h = hash(key(d));
    if (!same(d, TODAY) && h < 0.08) return 0;
    return 120 + h * 260;
  }
  let F = 0;
  for (let i = 1; i <= 30; i++) F += rawDay(new Date(2026, 10, i));
  F = 6290 / F;
  const cache = {};
  function dayVal(d) {
    const k = key(d);
    if (!(k in cache)) cache[k] = r5(rawDay(d) * F);
    return cache[k];
  }
  (function fixNovember() { // make November 2026 exactly 6 290 ₼
    let s = 0;
    for (let i = 1; i <= 30; i++) s += dayVal(new Date(2026, 10, i));
    cache[key(TODAY)] += 6290 - s;
  })();
  const HOURS = 12; // 09:00–21:00
  function hourVals(d) {
    const v = dayVal(d);
    if (!v) return new Array(HOURS).fill(0);
    let w = [];
    for (let i = 0; i < HOURS; i++) { const h = hash(key(d) * 100 + i); w.push(h < 0.72 ? 0 : h); }
    if (!w.some(Boolean)) w[3] = 1;
    const s = w.reduce((a, b) => a + b, 0);
    const out = w.map((x) => r5((v * x) / s));
    const diff = v - out.reduce((a, b) => a + b, 0);
    out[out.indexOf(Math.max(...out))] += diff;
    return out;
  }
  const dayCount = (d) => hourVals(d).filter(Boolean).length; // 1 completed appointment per busy hour
  const SERVICES = ["Manikür", "Saç boyama", "Kişi saç kəsimi", "Kirpik və qaş", "Pedikür + gel-lak örtük", "Qaş dizaynı", "Masaj"];
  const SHARES = [0.251, 0.194, 0.143, 0.127, 0.102, 0.07, 0.06];
  function top5(total, seed, count) {
    if (!total) return [];
    const list = SERVICES.map((n, i) => ({ name: n, v: r5(total * SHARES[i] * (0.8 + 0.4 * hash(seed * 10 + i))) }))
      .filter((s) => s.v > 0).sort((a, b) => b.v - a.v).slice(0, Math.min(5, count));
    if (list.length < SERVICES.length && list.length === count) { // few appointments: amounts must add up to total
      const rest = total - list.reduce((a, s) => a + s.v, 0);
      if (list.length) list[list.length - 1].v += rest;
      list.sort((a, b) => b.v - a.v);
    }
    return list.map((s) => ({ ...s, pct: Math.round((s.v / total) * 100) }));
  }

  // ---------- periods ----------
  function period(mode, off) {
    let bars = [], title, a11y, days = [];
    if (mode === "day") {
      const d = addDays(TODAY, off);
      days = [d];
      const hv = hourVals(d);
      bars = hv.map((v, i) => ({ v, x: i % 3 === 0 ? pad(9 + i) : "", full: `${pad(9 + i)}:00–${pad(10 + i)}:00`, n: v ? 1 : 0 }));
      const dn = `${d.getDate()} ${MONTHS_GEN[d.getMonth()]}`;
      title = off === 0 ? `Bu gün, ${dn}` : off === -1 ? `Dünən, ${dn}` : `${dn}, ${WD_FULL[wd(d)]}`;
    } else if (mode === "week") {
      const mon = addDays(TODAY, -wd(TODAY) + 7 * off);
      for (let i = 0; i < 7; i++) {
        const d = addDays(mon, i); days.push(d);
        bars.push({ v: dayVal(d), x: WD_SHORT[i], full: `${d.getDate()} ${MONTHS_GEN[d.getMonth()]}, ${WD_FULL[i]}`, n: dayCount(d), future: d > TODAY });
      }
      const sun = addDays(mon, 6);
      title = mon.getMonth() === sun.getMonth()
        ? `${mon.getDate()}–${sun.getDate()} ${MONTHS_GEN[sun.getMonth()]}`
        : `${mon.getDate()} ${MON_SHORT[mon.getMonth()]} – ${sun.getDate()} ${MON_SHORT[sun.getMonth()]}`;
      if (off === 0) title = "Bu həftə, " + title;
    } else {
      const m0 = new Date(TODAY.getFullYear(), TODAY.getMonth() + off, 1);
      const n = new Date(m0.getFullYear(), m0.getMonth() + 1, 0).getDate();
      const mi = m0.getMonth();
      for (let i = 1; i <= n; i++) days.push(new Date(m0.getFullYear(), mi, i));
      if (VARIANT === "B") { // by day
        bars = days.map((d) => ({ v: dayVal(d), x: [1, 8, 15, 22, 29].includes(d.getDate()) ? String(d.getDate()) : "",
          full: `${d.getDate()} ${MONTHS_GEN[mi]}, ${WD_FULL[wd(d)]}`, n: dayCount(d), future: d > TODAY }));
      } else { // by week of month: 1–7, 8–14, 15–21, 22–28, 29–end
        for (let s = 1; s <= n; s += 7) {
          const e = Math.min(s + 6, n);
          const chunk = days.slice(s - 1, e);
          bars.push({ v: chunk.reduce((a, d) => a + dayVal(d), 0), x: `${s}–${e}`, full: `${s}–${e} ${MONTHS_GEN[mi]}`,
            n: chunk.reduce((a, d) => a + dayCount(d), 0), future: chunk[0] > TODAY });
        }
      }
      title = `${MONTHS[mi]} ${m0.getFullYear()}`;
    }
    const total = bars.reduce((a, b) => a + b.v, 0);
    const count = days.reduce((a, d) => a + dayCount(d), 0);
    return { bars, title, total, count, top: top5(total, key(days[0]) + mode.length, count) };
  }

  // ---------- icons (Lucide, ISC) ----------
  const I = {
    house: '<path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"/><path d="M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    cal: '<path d="M8 2v4"/><path d="M16 2v4"/><rect width="18" height="18" x="3" y="4" rx="2"/><path d="M3 10h18"/>',
    chart: '<line x1="18" x2="18" y1="20" y2="10"/><line x1="12" x2="12" y1="20" y2="4"/><line x1="6" x2="6" y1="20" y2="14"/>',
    cog: '<circle cx="12" cy="12" r="3"/><path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z"/>',
    plus: '<path d="M5 12h14"/><path d="M12 5v14"/>',
    left: '<path d="m15 18-6-6 6-6"/>',
    right: '<path d="m9 18 6-6-6-6"/>',
    trend: '<polyline points="22 7 13.5 15.5 8.5 10.5 2 17"/><polyline points="16 7 22 7 22 13"/>',
    wallet: '<path d="M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1"/><path d="M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4"/>',
    check: '<rect width="8" height="4" x="8" y="2" rx="1" ry="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="m9 14 2 2 4-4"/>',
    x: '<path d="M18 6 6 18"/><path d="m6 6 12 12"/>',
  };
  const ic = (n) => `<svg viewBox="0 0 24 24" aria-hidden="true">${I[n]}</svg>`;

  // ---------- state ----------
  const S = { mode: "month", off: 0, sel: null, theme: "dark", state: "data" };
  const qs = new URLSearchParams(location.search);
  if (qs.get("theme")) S.theme = qs.get("theme");
  if (qs.get("state")) S.state = qs.get("state");
  if (qs.get("mode")) S.mode = qs.get("mode");
  let P = null;
  const MODES = [["day", "Gün"], ["week", "Həftə"], ["month", "Ay"]];
  const defaultSel = (p) => {
    if (VARIANT === "B") return null;
    for (let i = p.bars.length - 1; i >= 0; i--) if (p.bars[i].v > 0) return i;
    return null;
  };

  // ---------- pieces ----------
  const segHTML = () => `<div class="seg" role="radiogroup" aria-label="Dövr">${MODES.map(([m, l]) =>
    `<button class="t-labelLg" role="radio" aria-checked="${S.mode === m}" data-mode="${m}">${l}</button>`).join("")}</div>`;
  const pnavHTML = () => `<div class="pnav">
      <button class="iconbtn" data-off="-1" aria-label="Əvvəlki dövr">${ic("left")}</button>
      <span class="t-labelLg" aria-live="polite">${P.title}</span>
      <button class="iconbtn" data-off="1" aria-label="Növbəti dövr" ${S.off >= 0 ? "disabled" : ""}>${ic("right")}</button>
    </div>`;
  const countLabel = (n) => `${n} qeyd`;

  function niceMax(v) {
    if (v <= 0) return 100;
    const p = Math.pow(10, Math.floor(Math.log10(v)));
    for (const m of [1, 2, 2.5, 5, 10]) if (m * p >= v) return m * p;
    return 10 * p;
  }

  function chartHTML(h) {
    const max = niceMax(Math.max(...P.bars.map((b) => b.v)));
    const dense = P.bars.length > 12;
    const grid = VARIANT === "B"
      ? [0.5, 1].map((f) => `<div class="grid" style="bottom:${f * 100}%"><span class="t-micro">${String(max * f).replace(/\B(?=(\d{3})+(?!\d))/g, NB)}</span></div>`).join("")
      : "";
    const cols = P.bars.map((b, i) => `<div class="col${S.sel === i ? " sel" : ""}" data-i="${i}">
        <div class="bar${b.v ? "" : " zero"}" style="height:${b.v ? Math.max(3, (b.v / max) * 100) : 0}%"></div></div>`).join("");
    const xs = P.bars.map((b, i) => `<span class="t-micro${S.sel === i ? " sel" : ""}">${b.x}</span>`).join("");
    const label = `Sütun qrafiki: ${P.title}, gəlir. Ən çox: ${fmt(Math.max(...P.bars.map((b) => b.v)))}. Sol və sağ ox düymələri ilə seçin.`;
    return `<div class="plot${dense ? " dense" : ""}${S.sel !== null ? " has-sel" : ""}" style="height:${h}px" tabindex="0" role="slider"
        aria-label="${label}" aria-valuemin="0" aria-valuemax="${P.bars.length - 1}" aria-valuenow="${S.sel ?? 0}"
        aria-valuetext="${S.sel !== null ? P.bars[S.sel].full + ": " + fmt(P.bars[S.sel].v) : "seçilməyib"}">${grid}${cols}<div class="tooltip t-labelSm" hidden></div></div>
      <div class="xaxis${dense ? " dense" : ""}" aria-hidden="true">${xs}</div>`;
  }

  function listA(top) {
    return `<div class="card">${top.map((s) => `<div class="svc">
        <div class="line"><span class="name t-labelLg">${s.name}</span><span class="amt t-labelLg">${fmt(s.v)}</span></div>
        <div class="track"><div class="t"><div class="f" style="width:${s.pct}%"></div></div><span class="p t-labelSm muted">${s.pct}%</span></div>
      </div>`).join("")}</div>`;
  }
  function listB(top) {
    return `<div class="card">${top.map((s, i) => `<div class="svcrow">
        <span class="rank t-labelSmStrong muted">${i + 1}</span>
        <span class="name t-labelLg">${s.name}</span>
        <span class="pill t-labelSm">${s.pct}%</span>
        <span class="amt t-labelLg">${fmt(s.v)}</span></div>`).join("")}</div>`;
  }

  function emptyHTML() {
    return `<div class="card empty">
      <div class="big">${ic("chart")}</div>
      <div class="t-titleMd">Bu dövrdə gəlir yoxdur</div>
      <p class="t-bodySm muted" style="margin-top:8px">Qeydi «Tamamlandı» kimi qeyd etdikdə gəlir burada görünəcək.</p>
      <button class="btn t-labelLg">${ic("plus")} Qeyd əlavə et</button>
    </div>`;
  }

  function skeletonHTML() {
    return `<div class="sk" style="height:${VARIANT === "C" ? 128 : 150}px;margin-top:16px;border-radius:var(--radius-lg)"></div>
      <div class="sk" style="height:220px;margin-top:16px;border-radius:var(--radius-lg)"></div>
      <div class="sk" style="height:20px;width:120px;margin-top:24px"></div>
      ${[0, 1, 2].map(() => `<div class="sk" style="height:44px;margin-top:12px"></div>`).join("")}`;
  }

  const sectionTop = (sub) => `<div class="section"><div class="section-head"><span class="t-labelLg">Top-5 xidmət</span><span class="t-caption muted">${sub}</span></div>`;

  // ---------- variant bodies ----------
  function bodyA(empty) {
    const sel = S.sel !== null ? P.bars[S.sel] : null;
    return `<div class="hero">
        <div class="deco" aria-hidden="true">${ic("trend")}</div>
        <div class="t-labelMd">Gəlir</div>
        <div class="t-amountLg" style="margin-top:4px">${fmt(P.total)}</div>
        <div class="row"><div><div class="t-caption">Cəmi</div><div class="t-labelLg">${countLabel(P.count)}</div></div></div>
      </div>
      ${empty ? `<div class="section">${emptyHTML()}</div>` : `
      <div class="card" style="margin-top:16px">
        <div class="chart-head"><span class="t-labelLg">Gəlir dinamikası</span>
          <div class="readout" aria-live="polite"><div class="t-caption muted" data-r="full">${sel ? sel.full : ""}</div><div class="t-labelLg accent" data-r="v">${sel ? fmt(sel.v) : ""}</div></div></div>
        ${chartHTML(150)}
      </div>
      ${sectionTop("gəlirdən payı")}${listA(P.top)}</div>`}`;
  }

  function bodyB(empty) {
    const sel = S.sel !== null ? P.bars[S.sel] : null;
    return `<div style="margin-top:20px" aria-live="polite">
        <div class="t-caption muted" data-r="full">${sel ? sel.full : "Gəlir · " + P.title}</div>
        <div style="display:flex;align-items:center;justify-content:space-between;gap:8px">
          <div class="t-amountLg" data-r="v">${fmt(sel ? sel.v : P.total)}</div>
          <button class="chip t-labelSm" data-clear ${sel ? "" : "hidden"} aria-label="Seçimi sıfırla">${ic("x")} Bütün dövr</button>
        </div>
        <div class="t-bodyMd muted" data-r="n">Cəmi: ${countLabel(sel ? sel.n : P.count)}</div>
      </div>
      ${empty ? `<div class="section">${emptyHTML()}</div>` : `
      <div style="margin-top:28px">${chartHTML(190)}</div>
      ${sectionTop("gəlirdən payı")}${listB(P.top)}</div>`}`;
  }

  function bodyC(empty) {
    return `<div class="tiles">
        <div class="card tile wide"><div class="ico">${ic("wallet")}</div><div class="t-labelSm muted">Gəlir</div><div class="t-titleXl">${fmt(P.total)}</div></div>
        <div class="card tile"><div class="ico">${ic("check")}</div><div class="t-labelSm muted">Cəmi</div><div class="t-titleLg">${P.count} <span class="t-caption muted">qeyd</span></div></div>
      </div>
      ${empty ? `<div class="section">${emptyHTML()}</div>` : `
      <div class="card" style="margin-top:16px;padding-top:48px">${chartHTML(150)}</div>
      ${sectionTop("gəlirdən payı")}${listA(P.top)}</div>`}`;
  }

  // ---------- render ----------
  function render() {
    P = period(S.mode, S.off);
    if (S.sel === undefined || S.sel === "init") S.sel = defaultSel(P);
    const empty = S.state === "empty" || P.total === 0;
    if (S.state === "empty") { P.total = 0; P.count = 0; }
    const body = S.state === "loading" ? skeletonHTML()
      : VARIANT === "A" ? bodyA(empty) : VARIANT === "B" ? bodyB(empty) : bodyC(empty);
    phone.setAttribute("data-theme", S.theme);
    phone.innerHTML = `
      <div class="statusbar"><span>9:41</span><span class="icons" aria-hidden="true"><i style="width:17px;height:11px"></i><i style="width:15px;height:11px"></i><i style="width:25px;height:12px;border-radius:4px"></i></span></div>
      <div class="scroll">
        <h1 class="screen-title t-titleXl">Analitika</h1>
        ${segHTML()}
        ${pnavHTML()}
        ${body}
      </div>
      <nav class="nav" aria-label="Əsas naviqasiya">
        <a class="item" href="#" aria-label="Əsas">${ic("house")}<span class="t-navLabel" style="visibility:hidden">Əsas</span></a>
        <a class="item" href="#" aria-label="Təqvim">${ic("cal")}<span class="t-navLabel" style="visibility:hidden">Təqvim</span></a>
        <span class="gap"></span>
        <a class="item active" href="#" aria-current="page">${ic("chart")}<span class="t-navLabel">Analitika</span></a>
        <a class="item" href="#" aria-label="Ayarlar">${ic("cog")}<span class="t-navLabel" style="visibility:hidden">Ayarlar</span></a>
        <button class="fab" aria-label="SHEASY — yeni qeyd">${ic("plus")}</button>
      </nav>
      <div class="homebar" aria-hidden="true"></div>`;
    bind();
    if (VARIANT === "C") placeTooltip();
  }

  function setSel(i) {
    S.sel = i;
    const plot = phone.querySelector(".plot");
    if (!plot) return;
    plot.classList.toggle("has-sel", i !== null);
    plot.querySelectorAll(".col").forEach((c, k) => c.classList.toggle("sel", k === i));
    phone.querySelectorAll(".xaxis span").forEach((c, k) => c.classList.toggle("sel", k === i));
    const b = i !== null ? P.bars[i] : null;
    plot.setAttribute("aria-valuenow", i ?? 0);
    plot.setAttribute("aria-valuetext", b ? `${b.full}: ${fmt(b.v)}` : "seçilməyib");
    const r = (k) => phone.querySelector(`[data-r="${k}"]`);
    if (VARIANT === "A") { r("full").textContent = b ? b.full : ""; r("v").textContent = b ? fmt(b.v) : ""; }
    if (VARIANT === "B") {
      r("full").textContent = b ? b.full : "Gəlir · " + P.title;
      r("v").textContent = fmt(b ? b.v : P.total);
      r("n").textContent = "Cəmi: " + countLabel(b ? b.n : P.count);
      phone.querySelector("[data-clear]").hidden = !b;
    }
    if (VARIANT === "C") placeTooltip();
  }

  function placeTooltip() {
    const plot = phone.querySelector(".plot");
    if (!plot) return;
    const tip = plot.querySelector(".tooltip");
    if (S.sel === null) { tip.hidden = true; return; }
    const col = plot.querySelectorAll(".col")[S.sel];
    const bar = col.querySelector(".bar");
    const b = P.bars[S.sel];
    tip.textContent = `${b.full} · ${fmt(b.v)}`;
    tip.hidden = false;
    const pw = plot.clientWidth;
    const cx = col.offsetLeft + col.offsetWidth / 2;
    const half = tip.offsetWidth / 2;
    tip.style.left = Math.min(Math.max(cx, half), pw - half) + "px";
    tip.style.bottom = (bar.offsetHeight + 8) + "px";
  }

  function bind() {
    phone.querySelectorAll("[data-mode]").forEach((b) => b.onclick = () => { S.mode = b.dataset.mode; S.off = 0; S.sel = "init"; render(); });
    phone.querySelectorAll("[data-off]").forEach((b) => b.onclick = () => { S.off = Math.min(0, S.off + Number(b.dataset.off)); S.sel = "init"; render(); });
    const clr = phone.querySelector("[data-clear]");
    if (clr) clr.onclick = () => setSel(null);
    const plot = phone.querySelector(".plot");
    if (!plot) return;
    const idx = (e) => {
      const r = plot.getBoundingClientRect();
      return Math.max(0, Math.min(P.bars.length - 1, Math.floor(((e.clientX - r.left) / r.width) * P.bars.length)));
    };
    let down = false;
    plot.onpointerdown = (e) => { down = true; plot.setPointerCapture(e.pointerId); setSel(idx(e)); };
    plot.onpointermove = (e) => { if (down) setSel(idx(e)); };
    plot.onpointerup = plot.onpointercancel = () => { down = false; };
    plot.onkeydown = (e) => {
      const n = P.bars.length;
      if (e.key === "ArrowRight") { setSel(S.sel === null ? 0 : Math.min(n - 1, S.sel + 1)); e.preventDefault(); }
      if (e.key === "ArrowLeft") { setSel(S.sel === null ? n - 1 : Math.max(0, S.sel - 1)); e.preventDefault(); }
      if (e.key === "Escape" && VARIANT === "B") setSel(null);
    };
  }

  // ---------- page ----------
  const COPY = [
    ["Analitika", "Аналитика", "Analytics"],
    ["Gün / Həftə / Ay", "День / Неделя / Месяц", "Day / Week / Month"],
    ["Bu gün, 28 noyabr · Dünən", "Сегодня, 28 ноября · Вчера", "Today, 28 November · Yesterday"],
    ["Bu həftə, 23–29 noyabr", "Эта неделя, 23–29 ноября", "This week, 23–29 November"],
    ["Gəlir", "Доход", "Income"],
    ["Cəmi: 91 qeyd", "Всего: 91 запись", "Total: 91 appointments"],
    ["Gəlir dinamikası", "Динамика дохода", "Income trend"],
    ["Top-5 xidmət · gəlirdən payı", "Топ-5 услуг · доля дохода", "Top 5 services · share of income"],
    ["Bütün dövr", "Весь период", "Whole period"],
    ["Bu dövrdə gəlir yoxdur", "За этот период дохода нет", "No income for this period"],
    ["Qeydi «Tamamlandı» kimi qeyd etdikdə gəlir burada görünəcək.", "Отметьте запись как «Выполнено» — доход появится здесь.", "Mark an appointment as Completed and its income will appear here."],
    ["Qeyd əlavə et", "Добавить запись", "Add appointment"],
    ["Əvvəlki dövr / Növbəti dövr (a11y)", "Предыдущий / следующий период", "Previous / next period"],
  ];
  const NOTES = {
    A: "Градиентная карточка итога из Figma (D-24) + столбцы в карточке. «Ay» = недели месяца: 1–7, 8–14, 15–21, 22–28, 29–30 (5 столбцов). Текущий столбец выбран по умолчанию, тап/протяжка по графику меняет выбор, сумма — справа над графиком.",
    B: "Без градиентной карточки: крупная сумма над графиком, тап/протяжка по графику подменяет сумму значением столбца (как Apple Health / Stocks). «Ay» = по дням (28–31 тонкий столбец) с сеткой 50%/100%. Топ-5 — список с местом и долей в пилюле.",
    C: "Две плитки итога (Gəlir / Cəmi) в стиле «Bu gün» с Home, график в карточке со всплывающей подсказкой над выбранным столбцом. «Ay» = недели месяца. Градиент остаётся только на центральной кнопке.",
  };
  document.body.innerHTML = `
    <div class="phone" id="phone" data-theme="dark"></div>
    <aside class="demo">
      <h2>${VARIANT_TITLE}</h2>
      <p>${NOTES[VARIANT]}</p>
      <p>Данные — mock. «Сегодня» = 28.11.2026 (сб), ноябрь = 6&nbsp;290&nbsp;₼. Воскресенье — выходной (0). Стрелка ‹ — прошлые периоды; «Gün» на воскресенье показывает пустое состояние естественно.</p>
      <fieldset><legend>Тема</legend>
        <label><input type="radio" name="th" value="dark"> Tünd (dark)</label>
        <label><input type="radio" name="th" value="light"> Açıq (light)</label></fieldset>
      <fieldset><legend>Состояние</legend>
        <label><input type="radio" name="st" value="data"> Данные</label>
        <label><input type="radio" name="st" value="empty"> Пусто</label>
        <label><input type="radio" name="st" value="loading"> Загрузка</label></fieldset>
      <table><thead><tr><th>AZ</th><th>RU</th><th>EN</th></tr></thead><tbody>
        ${COPY.map((r) => `<tr><td>${r[0]}</td><td>${r[1]}</td><td>${r[2]}</td></tr>`).join("")}
      </tbody></table>
    </aside>`;
  const phone = document.getElementById("phone");
  document.querySelectorAll('input[name="th"]').forEach((r) => { r.checked = r.value === S.theme; r.onchange = () => { S.theme = r.value; render(); }; });
  document.querySelectorAll('input[name="st"]').forEach((r) => { r.checked = r.value === S.state; r.onchange = () => { S.state = r.value; render(); }; });
  S.sel = "init";
  render();
})();
