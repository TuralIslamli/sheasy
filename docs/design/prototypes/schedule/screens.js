/* «İş qrafiki» prototype — UI-24 (weekly hours + breaks) and UI-31 (days off, conflicts, calendar marks).
   VARIANT "A" = inline day rows (as written in UI-24); "B" = compact day rows + day editor sheet (chosen, D-50).
   FB-04 (B only): row «Ümumi fasilə» + CommonBreakSheet, block «Digər günlərə də tətbiq et» in the day sheet. Mock data only. */
(function () {
  "use strict";
  const { ic, appbar, field, sw, sheet, dialog, toast, sk, wheel, errorBlock, WDF, WD, MGEN, esc } = Proto;
  const A = VARIANT === "A";

  // ---------- mock data (today = 29.11.2026, bazar) ----------
  const WEEK = [
    { on: true, s: "10:00", e: "19:00", br: [["13:00", "14:00"]] },
    { on: true, s: "10:00", e: "19:00", br: [["13:00", "14:00"]] },
    { on: true, s: "10:00", e: "19:00", br: [["13:00", "14:00"]] },
    { on: true, s: "10:00", e: "19:00", br: [["13:00", "14:00"]] },
    { on: true, s: "10:00", e: "19:00", br: [["13:00", "14:00"], ["16:30", "16:45"]] },
    { on: true, s: "10:00", e: "16:00", br: [] },
    { on: false, s: "10:00", e: "19:00", br: [] },
  ];
  const DAYS_OFF = [
    { t: "28 noyabr – 1 dekabr", l: "Ailə tədbiri", ongoing: true },
    { t: "15 dekabr", l: "" },
    { t: "20 dekabr – 5 yanvar", l: "Məzuniyyət" },
  ];
  const CONFLICTS = [
    { d: "5 dekabr, şənbə", t: "17:00 – 18:00", c: "Murad Əliyev", s: "Pedikür", r: "outside", ph: false },
    { d: "15 dekabr, çərşənbə axşamı", t: "12:00 – 12:45", c: "Səbinə Quliyeva", s: "Manikür", r: "day_off", ph: true },
    { d: "21 dekabr, bazar ertəsi", t: "11:00 – 12:00", c: "Leyla Məmmədova", s: "Gel-lak örtük", r: "day_off", ph: true },
  ];
  const brText = (b) => `${b[0]} – ${b[1]}`;
  const chev = () => ic("right").replace("<svg", '<svg class="chev"');
  const copyWeek = (w) => w.map((d) => ({ ...d, br: d.br.slice() }));
  const NO_BREAKS = WEEK.map((d) => ({ ...d, br: [] }));
  const ALL_OFF = WEEK.map((d) => ({ ...d, on: false, br: [] }));

  // ---------- FB-04 rules 2 and 8 (same logic as the spec, so mock states are consistent) ----------
  const min = (t) => +t.slice(0, 2) * 60 + +t.slice(3);
  function commonBreak(week) {
    const work = week.filter((d) => d.on);
    const groups = {};
    work.forEach((d) => new Set(d.br.map(brText)).forEach((k) => { groups[k] = (groups[k] || 0) + 1; }));
    const best = Object.entries(groups).sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))[0];
    if (!best || (best[1] < 2 && best[1] !== work.length)) return null;
    return { b: best[0].split(" – "), n: best[1] };
  }
  function notFitting(week, old, next, days) {
    return days.filter((i) => {
      const d = week[i], others = d.br.filter((b) => !(old && brText(b) === brText(old)));
      const [s, e] = next.map(min);
      return !(min(d.s) < s && e < min(d.e)) || others.length >= 3 || others.some((b) => s < min(b[1]) && min(b[0]) < e);
    });
  }

  function commonRow(week) {
    const working = week.filter((d) => d.on).length, c = commonBreak(week);
    const sub = !working ? "Əvvəlcə iş günlərini seçin" : c ? `${brText(c.b)} · ${c.n} gün` : "Təyin edilməyib";
    return `<div class="card flush mt3"><button class="li" ${working ? `data-go="common:${c ? "edit" : "new"}"` : 'disabled style="opacity:.5"'} aria-label="Ümumi fasilə: ${sub}${working ? ". Redaktə et" : ""}">
      <span class="plate">${ic("coffee")}</span>
      <span class="grow"><span class="t-labelLg" style="display:block">Ümumi fasilə</span><span class="t-caption muted">${sub}</span></span>${chev()}</button></div>`;
  }
  const dayChip = (i, on, bad) => `<button class="chip t-labelLg${on ? " on" : ""}${bad ? " err" : ""}" style="padding:0;width:44px" aria-pressed="${on}" aria-label="${WDF[i]}${bad ? ", sığmır" : ""}">${WD[i]}</button>`;

  // ---------- pieces ----------
  const banner = (n) => `<button class="banner mt2" data-go="conflicts:three" aria-label="${n} qeyd qrafikdən kənardadır. Siyahını aç">${ic("alert")}
      <span class="grow t-labelLg">${n} qeyd qrafikdən kənardadır</span>${ic("right")}</button>`;

  function dayRowA(i, d, opt = {}) {
    const err = opt.err;
    return `<div class="card mt3" style="padding:12px 16px">
      ${sw(d.on, WDF[i], d.on ? "" : "İstirahət", `aria-label="${WDF[i]}"`)}
      ${d.on ? `<button class="input select mt2" style="min-height:48px" data-go="editor:hours" aria-label="${WDF[i]} iş saatları ${d.s} – ${d.e}">
          <span class="row grow">${ic("clock")}<span class="t-labelLg">${d.s} – ${d.e}</span></span>${ic("right")}</button>
        ${d.br.map((b, k) => `<div class="row mt2" style="min-height:44px;padding-left:4px">
          <span class="plate ${err && k === err.k ? "danger" : ""}" style="width:32px;height:32px">${ic("coffee")}</span>
          <span class="grow"><span class="t-bodyMd">Fasilə ${brText(b)}</span>${err && k === err.k ? `<span class="t-labelSm error-t" style="display:block">${err.msg}</span>` : ""}</span>
          <button class="iconbtn" aria-label="Fasiləni sil ${brText(b)}">${ic("x")}</button></div>`).join("")}
        ${d.br.length < 3 ? `<button class="btn ghost" style="padding-left:4px" data-go="editor:add">${ic("plus")} Fasilə əlavə et</button>` : ""}` : ""}
    </div>`;
  }

  function dayRowB(i, d) {
    const sub = d.on ? `${d.s} – ${d.e}` : "İstirahət";
    const br = d.on && d.br.length ? (d.br.length === 1 ? `Fasilə ${brText(d.br[0])}` : `${d.br.length} fasilə`) : "";
    return `<button class="li" data-go="day:default" aria-label="${WDF[i]}: ${sub}${br ? ", " + br : ""}. Redaktə et">
      <span class="grow"><span class="t-labelLg" style="display:block">${WDF[i]}</span>${br ? `<span class="t-caption muted">${br}</span>` : ""}</span>
      <span class="t-labelLg ${d.on ? "" : "muted"}">${sub}</span>${ic("right").replace("<svg", '<svg class="chev"')}</button>`;
  }

  function daysOffSection(list, loading) {
    return `<div class="section"><div class="section-head"><h2 class="t-labelLg">İstirahət günləri</h2></div>
      ${loading ? `<div class="card">${sk(20, "60%")}${sk(16, "40%", "margin-top:8px")}${sk(20, "70%", "margin-top:20px")}</div>` :
        list.length ? `<div class="card flush">${list.map((x, i) => `<button class="li" data-go="dayoff:${x.ongoing ? "edit" : "editfuture"}" aria-label="${x.t}${x.l ? ", " + x.l : ""}. Redaktə et">
          <span class="plate ${x.ongoing ? "warn" : ""}">${ic(x.l === "Məzuniyyət" ? "plane" : "calOff")}</span>
          <span class="grow"><span class="t-labelLg" style="display:block">${x.t}</span>${x.l ? `<span class="t-caption muted">${esc(x.l)}</span>` : ""}</span>
          ${x.ongoing ? '<span class="pill warn t-labelSm">Davam edir</span>' : ""}${ic("right").replace("<svg", '<svg class="chev"')}</button>`).join("")}</div>`
        : `<div class="card empty" style="padding:24px"><div class="big">${ic("calOff")}</div><div class="t-titleMd">Hələ istirahət günü yoxdur</div>
          <p class="t-bodySm muted mt2">Məzuniyyət və ya qeyri-iş günü əlavə edin — həmin tarixlərdə online qeyd bağlı olacaq.</p></div>`}
      <button class="btn secondary block mt3" data-go="dayoff:range">${ic("plus")} İstirahət günü əlavə et</button></div>`;
  }

  function scheduleScreen(st, base) {
    const loading = st === "loading", error = st === "error";
    const conflicts = ["data", "dirty", "unsaved"].includes(st) ? 3 : 0;
    const week = copyWeek(Array.isArray(base) ? base : (st === "nobreak" ? NO_BREAKS : st === "nodays" ? ALL_OFF : WEEK));
    let errInfo = null;
    if (st === "validation") { week[0].br = [["13:00", "14:00"], ["18:30", "19:30"]]; errInfo = { k: 1, msg: "Fasilə iş saatlarının içində olmalıdır" }; }
    if (st === "dirty" || st === "unsaved") week[5].e = "17:00";
    const dirty = A && ["dirty", "unsaved", "validation", "saving"].includes(st);
    let weekly;
    if (loading) weekly = A ? [0, 1, 2].map(() => `<div class="card mt3">${sk(24, "50%")}${sk(44, "100%", "margin-top:12px")}</div>`).join("")
      : `<div class="card">${[0, 1, 2, 3, 4, 5, 6].map(() => sk(20, "100%", "margin:14px 0")).join("")}</div>`;
    else if (error) weekly = errorBlock();
    else weekly = A ? week.map((d, i) => dayRowA(i, d, i === 0 ? { err: errInfo } : {})).join("")
      : `<div class="card flush">${week.map((d, i) => dayRowB(i, d)).join("")}</div>${commonRow(week)}`;
    const list = st === "empty" ? [] : DAYS_OFF;
    return `${Proto.statusbar()}<div class="scroll no-nav" style="${A ? "padding-bottom:140px" : ""}">
      ${appbar("İş qrafiki")}
      ${conflicts ? banner(conflicts) : ""}
      <div class="section" style="margin-top:${conflicts ? 20 : 8}px"><div class="section-head"><h2 class="t-labelLg">Həftəlik iş saatları</h2></div>
        ${weekly}
        ${!error ? `<p class="t-caption muted mt3 row" style="gap:6px;padding:0 4px">${ic("info").replace("<svg", '<svg style="width:16px;height:16px"')}Dəyişiklik mövcud qeydləri ləğv etmir</p>` : ""}
      </div>
      ${error ? "" : daysOffSection(list, loading)}
    </div>
    ${A ? `<div class="bottombar"><button class="btn block${st === "saving" ? " loading" : ""}" ${dirty && st !== "validation" ? "" : "disabled"} data-go="saved">Saxla</button></div>` : ""}
    ${st === "saved" ? toast("Yadda saxlanıldı", "checkCircle", A ? "" : "") : ""}
    ${st === "unsaved" ? dialog("Dəyişikliklər saxlanılmasın?", "Şənbə günü üçün etdiyiniz dəyişiklik itəcək.",
      `<button class="btn danger block">Saxlama</button><button class="btn secondary block" data-go="dirty">Geri</button>`) : ""}`;
  }

  // ---------- time range / break editor (used by A sheets and B day sheet) ----------
  function timePair(label, s, e, active, err) {
    return `<div><span class="label t-labelSm">${label}</span>
      <div class="row" style="gap:8px">
        <button class="input select" style="flex:1;${active === "s" ? "border-color:var(--border-focus);box-shadow:0 0 0 1px var(--border-focus)" : ""}" aria-label="${label}, başlama ${s}"><span class="col"><span class="t-caption muted">Başlama</span><span class="t-titleSm">${s}</span></span></button>
        <span class="muted">–</span>
        <button class="input select${err ? " err" : ""}" style="flex:1;${active === "e" ? "border-color:var(--border-focus);box-shadow:0 0 0 1px var(--border-focus)" : ""}" aria-label="${label}, bitmə ${e}"><span class="col"><span class="t-caption muted">Bitmə</span><span class="t-titleSm">${e}</span></span></button>
      </div>${err ? `<div class="errmsg t-labelSm">${ic("alert")}<span>${err}</span></div>` : ""}
      ${active ? wheel(...(active === "s" ? s : e).split(":")) : ""}</div>`;
  }

  function daySheet(st) {
    const d = { ...WEEK[0], br: WEEK[0].br.slice() };
    if (st === "three") d.br = [["12:00", "12:15"], ["13:00", "14:00"], ["16:30", "16:45"]];
    if (st === "outside") d.br.push(["18:30", "19:30"]);
    if (st === "overlap") d.br.push(["13:30", "14:30"]);
    if (st === "order") { d.s = "19:00"; d.e = "10:00"; }
    if (st === "copy") { d.s = "09:00"; d.e = "18:00"; }
    const copyTo = st === "copy" ? [1, 2, 3, 4] : [];
    const off = st === "off";
    const brErr = (k) => (st === "outside" && k === 1 ? "Fasilə iş saatlarının içində olmalıdır" : st === "overlap" && k === 1 ? "Fasilələr üst-üstə düşür" : "");
    const invalid = ["outside", "overlap", "order"].includes(st);
    const body = `${sw(!off, "İş günü", off ? "İstirahət — online qeyd bağlıdır" : "", 'aria-label="İş günü"')}
      ${off ? `<p class="t-bodySm muted mt3">Saatlar və fasilələr yadda qalır: günü yenidən açsanız, geri qayıdacaq.</p>` : `
      <div class="mt4">${timePair("İş saatları", d.s, d.e, st === "default" ? "" : st === "picker" ? "e" : "", st === "order" ? "Başlama vaxtı bitmə vaxtından əvvəl olmalıdır" : "")}</div>
      <div class="mt5"><span class="label t-labelSm">Fasilələr · ${d.br.length}/3</span>
        ${d.br.map((b, k) => `<div class="row" style="min-height:52px;border-bottom:1px solid var(--border-default)">
          <span class="plate ${brErr(k) ? "danger" : ""}" style="width:32px;height:32px">${ic("coffee")}</span>
          <span class="grow"><span class="t-bodyMd">${brText(b)}</span>${brErr(k) ? `<span class="t-labelSm error-t" style="display:block">${brErr(k)}</span>` : ""}</span>
          <button class="iconbtn" aria-label="Fasiləni sil ${brText(b)}">${ic("trash")}</button></div>`).join("")}
        ${st === "addbreak" ? `<div class="mt3">${timePair("Yeni fasilə", "15:00", "15:15", "s")}</div>` : ""}
        ${d.br.length < 3 && st !== "addbreak" ? `<button class="btn ghost" style="padding-left:0" data-go="addbreak">${ic("plus")} Fasilə əlavə et</button>` : ""}
        ${d.br.length >= 3 ? `<p class="t-caption muted mt2">Gündə ən çox 3 fasilə</p>` : ""}
      </div>
      ${A ? "" : `<div class="mt5" style="border-top:1px solid var(--border-default);padding-top:16px">
        <span class="label t-labelSm">Digər günlərə də tətbiq et</span>
        <p class="t-caption muted" style="margin-bottom:8px">Seçilmiş günlərin saatları və fasilələri bu günlə eyni olacaq</p>
        <div class="row" style="gap:6px">${[1, 2, 3, 4, 5, 6].map((i) => dayChip(i, copyTo.includes(i))).join("")}</div></div>`}`}`;
    const foot = `<button class="btn block${st === "saving" ? " loading" : ""}" ${invalid ? "disabled" : ""} data-go="schedule:saved">Saxla</button>`;
    return scheduleScreen("data") + sheet("Bazar ertəsi", body, foot);
  }

  function breakSheetA(st) {
    const isHours = st === "hours";
    const body = isHours ? timePair("Bazar ertəsi", "10:00", "19:00", "e")
      : timePair("Fasilə", st === "err" ? "18:30" : "15:00", st === "err" ? "19:30" : "15:15", "s", st === "err" ? "Fasilə iş saatlarının içində olmalıdır" : "");
    return scheduleScreen("data") + sheet(isHours ? "İş saatları" : "Fasilə əlavə et", body,
      `<button class="btn block" ${st === "err" ? "disabled" : ""} data-go="schedule:dirty">Hazır</button>`);
  }

  // ---------- FB-04: common break sheet (B) ----------
  function commonSheet(st) {
    const base = copyWeek(st === "new" ? NO_BREAKS : WEEK);
    const c = commonBreak(base), work = [0, 1, 2, 3, 4, 5, 6].filter((i) => base[i].on);
    let val = c ? c.b.slice() : ["13:00", "14:00"];
    let sel = c ? work.filter((i) => base[i].br.some((b) => brText(b) === brText(c.b))) : work.slice();
    if (st === "notfit") { val = ["16:00", "17:00"]; sel = work.slice(); }
    if (st === "order") val = ["14:00", "13:00"];
    if (st === "nodays") sel = [];
    const orderErr = min(val[0]) >= min(val[1]);
    const bad = orderErr ? [] : notFitting(base, c && c.b, val, sel);
    const disabled = orderErr || bad.length || !sel.length;
    const body = `<p class="t-bodySm muted">Seçilmiş iş günlərinə əlavə olunur. Sonra hər günü ayrıca dəyişə bilərsiniz.</p>
      <div class="mt4">${timePair("Fasilə", val[0], val[1], st === "picker" ? "s" : "", orderErr ? "Başlama vaxtı bitmə vaxtından əvvəl olmalıdır" : "")}</div>
      <div class="mt5"><span class="label t-labelSm">Günlər</span>
        <div class="row" style="gap:6px">${work.map((i) => dayChip(i, sel.includes(i), bad.includes(i))).join("")}</div>
        ${bad.length ? `<div class="errmsg t-labelSm" role="alert">${ic("alert")}<span>Bu günlərə sığmır: ${bad.map((i) => WD[i]).join(", ")}. Günü seçimdən çıxarın və ya vaxtı dəyişin.</span></div>` : ""}
      </div>
      ${c ? `<button class="btn ghost danger mt3" style="padding-left:0" data-go="schedule:saved">${ic("trash")} Fasiləni sil</button>` : ""}
      ${st === "error" ? `<div class="errmsg t-labelSm" role="alert">${ic("alert")}<span>Xəta baş verdi. Yenidən cəhd edin</span></div>` : ""}`;
    const foot = `<button class="btn block${st === "saving" ? " loading" : ""}" ${disabled ? "disabled" : ""} data-go="schedule:saved">Saxla</button>`;
    return scheduleScreen("nobanner", base) + sheet("Ümumi fasilə", body, foot);
  }

  // ---------- day-off editor ----------
  function monthGrid(y, m, sel, opt = {}) {
    const first = new Date(y, m, 1), n = new Date(y, m + 1, 0).getDate(), lead = Proto.wd(first);
    const today = new Date(2026, 10, 29);
    let cells = WD.map((w) => `<span class="wd t-micro">${w}</span>`).join("");
    for (let i = 0; i < lead; i++) cells += "<span></span>";
    for (let d = 1; d <= n; d++) {
      const dt = new Date(y, m, d), k = +dt;
      const past = dt < today;
      const inR = sel && k >= +sel[0] && k <= +sel[1];
      const cls = ["d", past ? "past" : "", +dt === +today ? "today" : "", inR ? "inrange" : "", sel && k === +sel[0] ? "rs" : "", sel && k === +sel[1] ? "re" : "",
        opt.lockStart && sel && k === +sel[0] ? "lock" : ""].filter(Boolean).join(" ");
      cells += `<button class="${cls}" ${past ? "disabled" : ""} aria-label="${d} ${MGEN[m]}${inR ? ", seçilib" : ""}"><span class="t-labelMd">${d}</span></button>`;
    }
    return `<div class="row between" style="margin:4px -8px 4px"><button class="iconbtn" aria-label="Əvvəlki ay" ${m === 10 ? "disabled" : ""}>${ic("left")}</button>
      <span class="t-labelLg">${Proto.MONTHS[m]} ${y}</span><button class="iconbtn" aria-label="Növbəti ay">${ic("right")}</button></div><div class="mgrid">${cells}</div>`;
  }

  function dayOffSheet(st) {
    const range = st !== "day";
    const ongoing = st === "edit";
    const edit = ongoing || st === "editfuture" || st === "delete";
    const sel = st === "day" ? [new Date(2026, 11, 31), new Date(2026, 11, 31)]
      : ongoing ? [new Date(2026, 10, 28), new Date(2026, 11, 1)]
      : st === "editfuture" || st === "delete" ? [new Date(2026, 11, 15), new Date(2026, 11, 15)]
      : [new Date(2026, 11, 20), new Date(2027, 0, 5)];
    const summary = st === "day" ? "31 dekabr, cümə axşamı" : ongoing ? "28 noyabr – 1 dekabr" : st === "editfuture" || st === "delete" ? "15 dekabr" : "20 dekabr – 5 yanvar";
    const err = st === "overlap" ? "Bu tarixlər artıq istirahət günlərinə daxildir" : st === "toolong" ? "Ən çox 1 il seçmək olar" : "";
    const body = `${edit && !ongoing ? "" : `<div class="seg" role="radiogroup" aria-label="Rejim" ${ongoing ? 'aria-disabled="true"' : ""}>
        <button role="radio" aria-checked="${!range}" class="t-labelLg" data-go="day"><span>Gün</span></button><button role="radio" aria-checked="${range}" class="t-labelLg" data-go="range"><span>Tarix aralığı</span></button></div>`}
      <div class="card mt3 raisedctx" style="padding:12px 16px;background:var(--bg-surfaceRaised);border-color:${err ? "var(--status-error)" : "var(--border-strong)"}">
        <div class="row between"><span class="col"><span class="t-caption muted">${range ? "Seçilmiş tarixlər" : "Seçilmiş gün"}</span><span class="t-titleSm">${summary}</span></span>
        ${range && !ongoing && st !== "editfuture" && st !== "delete" ? '<span class="pill neutral t-labelSm">17 gün</span>' : ""}</div>
        ${ongoing ? `<p class="t-caption muted mt1">${ic("lock").replace("<svg", '<svg style="width:12px;height:12px;vertical-align:-1px"')} Başlanğıc tarixi keçib — yalnız bitmə tarixini dəyişmək olar</p>` : ""}
      </div>
      ${err ? `<div class="errmsg t-labelSm">${ic("alert")}<span>${err}</span></div>` : ""}
      <div class="mt3">${monthGrid(2026, ongoing ? 10 : 11, sel)}</div>
      ${field({ label: "Açıqlama (istəyə görə)", value: st === "day" ? "" : ongoing ? "Ailə tədbiri" : st === "editfuture" || st === "delete" ? "" : "Məzuniyyət", placeholder: "Məs.: Məzuniyyət", help: "Müştərilər bunu görmür", cls: "mt4" })}
      ${edit ? `<button class="btn ghost danger mt2" style="padding-left:0" data-go="delete">${ic("trash")} Sil</button>` : ""}`;
    const foot = `<button class="btn block${st === "saving" ? " loading" : ""}" ${err ? "disabled" : ""} data-go="conflicts:three">Saxla</button>`;
    return scheduleScreen("data") + sheet(edit ? "İstirahət günü" : "İstirahət günü əlavə et", body, foot, { full: true }) +
      (st === "delete" ? dialog("İstirahət günü silinsin?", "15 dekabr yenidən iş günü olacaq və müştərilər bu tarixə online qeyd edə biləcək.",
        `<button class="btn danger block" data-go="schedule:data">Sil</button><button class="btn secondary block" data-go="editfuture">Geri</button>`) : "");
  }

  // ---------- conflicts sheet ----------
  function conflictsSheet(st) {
    let items = CONFLICTS.slice();
    if (st === "after") items = items.filter((x) => x.c !== "Səbinə Quliyeva");
    const many = st === "many";
    if (many) items = items.concat([
      { d: "22 dekabr, çərşənbə axşamı", t: "10:00 – 11:00", c: "Aysel Hüseynova", s: "Pedikür", r: "day_off", ph: true },
      { d: "23 dekabr, çərşənbə", t: "14:00 – 15:30", c: "Günay Rzayeva", s: "Manikür + gel-lak", r: "day_off", ph: true },
    ]);
    const total = many ? 120 : items.length;
    const body = `<p class="t-bodyMd">${total} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın</p>
      <div class="mt4">${items.map((x) => `<div class="row" style="border-bottom:1px solid var(--border-default);padding:12px 0;align-items:flex-start">
        <button class="grow col" style="gap:2px;min-height:44px" aria-label="${x.d}, ${x.t}, ${x.c}, ${x.s}. Qeydi aç">
          <span class="t-labelSm muted">${x.d}</span>
          <span class="t-titleSm">${x.t} · ${x.c}</span>
          <span class="t-bodySm muted">${x.s}</span>
          <span class="pill ${x.r === "day_off" ? "warn" : "neutral"} t-labelSm mt1" style="align-self:flex-start">${x.r === "day_off" ? "İstirahət günü" : "İş saatlarından kənar"}</span>
        </button>
        ${x.ph ? `<button class="btn secondary sm" aria-label="Zəng et: ${x.c}">${ic("phone")} Zəng et</button>` : ""}
      </div>`).join("")}
      ${many ? '<p class="t-labelMd muted mt4" style="text-align:center">… və daha 20 qeyd</p><p class="t-caption muted mt1" style="text-align:center">(prototipdə 100 qeyddən 5-i göstərilib)</p>' : ""}</div>`;
    return scheduleScreen("data") + sheet("Qrafikdən kənar qeydlər", body, `<button class="btn secondary block" data-go="schedule:data">Bağla</button>`) +
      "";
  }

  // ---------- calendar day-off marks (UI-25 widgets, UI-31) ----------
  function calendar(st) {
    const month = st === "month";
    const week = [14, 15, 16, 17, 18, 19, 20];
    const off = (d) => d === 15 || d >= 20 || (month && d <= 1);
    const isOffDay = (d, m) => (m === 11 && (d === 15 || d >= 20)) || (m === 10 && d >= 28);
    const strip = `<div class="card" style="padding:16px 12px 8px">
      <div class="t-labelLg" style="padding:0 4px">Dekabr 2026</div>
      <div class="mgrid mt3">${WD.map((w, i) => `<span class="wd t-micro" style="${i > 4 ? "color:var(--status-error)" : ""}">${w}</span>`).join("")}
      ${week.map((d) => `<button class="d" aria-label="${d} dekabr${off(d) ? ", istirahət günü" : ""}${d === 15 ? ", seçilib" : ""}">
        <span class="t-labelMd ${off(d) && d !== 15 ? "hatch" : ""}" style="${d === 15 ? "background:var(--accent-fill);color:var(--text-onAccent)" : off(d) ? "color:var(--text-secondary)" : ""}">${d}</span></button>`).join("")}</div>
      <button class="btn ghost block t-labelSm" style="color:var(--text-secondary)">${ic("down")} Ayı göstər</button></div>`;
    let m = "";
    if (month) {
      const first = new Date(2026, 11, 1), lead = Proto.wd(first);
      m = `<div class="card" style="padding:12px">
        <div class="row between" style="margin:0 -4px"><button class="iconbtn" aria-label="Əvvəlki ay">${ic("left")}</button><span class="t-labelLg">Dekabr 2026</span><button class="iconbtn" aria-label="Növbəti ay">${ic("right")}</button></div>
        <div class="mgrid mt2">${WD.map((w, i) => `<span class="wd t-micro" style="${i > 4 ? "color:var(--status-error)" : ""}">${w}</span>`).join("")}
        ${"<span></span>".repeat(lead)}${Array.from({ length: 31 }, (_, i) => i + 1).map((d) => `<button class="d" aria-label="${d} dekabr${isOffDay(d, 11) ? ", istirahət günü" : ""}">
          <span class="t-labelMd ${isOffDay(d, 11) && d !== 15 ? "hatch" : ""}" style="${d === 15 ? "background:var(--accent-fill);color:var(--text-onAccent)" : isOffDay(d, 11) ? "color:var(--text-secondary)" : ""}">${d}</span></button>`).join("")}</div>
        <div class="row mt2" style="gap:8px;padding:0 4px"><span class="hatch" style="width:20px;height:14px;border-radius:4px;display:inline-block"></span><span class="t-caption muted">İstirahət günləri</span></div>
        <button class="btn ghost block t-labelSm" style="color:var(--text-secondary)">${ic("up")} Yığ</button></div>`;
    }
    return `${Proto.statusbar()}<div class="scroll">
      <div style="height:8px"></div>${month ? m : strip}
      <div class="row between mt5" style="padding:0 4px"><span class="col"><span class="row" style="gap:8px"><span class="t-labelLg">15 dekabr</span><span class="pill warn t-labelSm">${ic("calOff")} İstirahət</span></span>
        <span class="t-caption muted">Çərşənbə axşamı · 1 qeyd · 30 ₼</span></span>
        <button class="btn sm" aria-label="Yeni qeyd">${ic("plus")} Qeyd</button></div>
      <div class="banner info mt3">${ic("info")}<span class="t-bodySm">İstirahət günü — online qeyd bağlıdır. Bu gün üçün 1 qeyd qalıb, o ləğv edilməyib.</span></div>
      <div class="card mt3" style="border-left:3px solid var(--text-accent)">
        <div class="row between"><span class="t-titleSm">Səbinə Quliyeva</span><span class="t-labelLg">30 ₼</span></div>
        <div class="t-bodyMd muted">Manikür</div>
        <div class="row mt2" style="gap:8px"><span class="pill t-labelSm">${ic("clock")} 12:00 – 12:45</span><span class="pill neutral t-labelSm">45 dəq</span><span class="pill t-labelSm">Gözlənilir</span></div>
      </div>
    </div>${Proto.nav("cal")}`;
  }

  // ---------- registry ----------
  const C_SCHED = [
    ["İş qrafiki", "График работы", "Work schedule"],
    ["Həftəlik iş saatları", "Рабочие часы по дням недели", "Weekly working hours"],
    ["Bazar ertəsi … Bazar", "Понедельник … Воскресенье", "Monday … Sunday"],
    ["İstirahət", "Выходной", "Day off"],
    ["Fasilə 13:00 – 14:00 · 2 fasilə", "Перерыв 13:00 – 14:00 · 2 перерыва", "Break 13:00 – 14:00 · 2 breaks"],
    ["Fasilə əlavə et", "Добавить перерыв", "Add break"],
    ["Dəyişiklik mövcud qeydləri ləğv etmir", "Изменение не отменяет существующие записи", "Changes do not cancel existing appointments"],
    ["{count} qeyd qrafikdən kənardadır", "{count} запись/записи/записей вне графика", "{count} appointment(s) outside your schedule"],
    ["İstirahət günləri", "Выходные дни", "Days off"],
    ["Davam edir", "Идёт сейчас", "Ongoing"],
    ["İstirahət günü əlavə et", "Добавить выходной", "Add a day off"],
    ["Hələ istirahət günü yoxdur", "Выходных пока нет", "No days off yet"],
    ["Məzuniyyət və ya qeyri-iş günü əlavə edin — həmin tarixlərdə online qeyd bağlı olacaq.", "Добавьте отпуск или нерабочий день — в эти даты онлайн-запись будет закрыта.", "Add a vacation or a non-working day — online booking will be closed on those dates."],
    ["Saxla · Yadda saxlanıldı", "Сохранить · Сохранено", "Save · Saved"],
    ["Dəyişikliklər saxlanılmasın? · Saxlama · Geri", "Не сохранять изменения? · Не сохранять · Назад", "Discard changes? · Discard · Back"],
    ["Fasilə iş saatlarının içində olmalıdır", "Перерыв должен быть внутри рабочего времени", "The break must be within working hours"],
    ["Xəta baş verdi. Yenidən cəhd edin · Yenidən cəhd et", "Произошла ошибка. Попробуйте снова · Повторить", "Something went wrong. Try again · Try again"],
  ];
  const C_DAY = [
    ["İş günü", "Рабочий день", "Working day"],
    ["İstirahət — online qeyd bağlıdır", "Выходной — онлайн-запись закрыта", "Day off — online booking closed"],
    ["Saatlar və fasilələr yadda qalır: günü yenidən açsanız, geri qayıdacaq.", "Часы и перерывы сохранятся: если снова включить день, они вернутся.", "Hours and breaks are kept: turn the day back on to restore them."],
    ["İş saatları · Başlama · Bitmə", "Рабочие часы · Начало · Конец", "Working hours · Start · End"],
    ["Fasilələr · 2/3", "Перерывы · 2/3", "Breaks · 2/3"],
    ["Yeni fasilə", "Новый перерыв", "New break"],
    ["Gündə ən çox 3 fasilə", "Не больше 3 перерывов в день", "Up to 3 breaks a day"],
    ["Başlama vaxtı bitmə vaxtından əvvəl olmalıdır", "Начало должно быть раньше окончания", "Start must be before end"],
    ["Fasilələr üst-üstə düşür", "Перерывы пересекаются", "Breaks overlap"],
    ["Hazır (variant A)", "Готово", "Done"],
  ];
  const C_COMMON = [
    ["Ümumi fasilə", "Общий перерыв", "Common break"],
    ["Təyin edilməyib", "Не задан", "Not set"],
    ["{start} – {end} · {n} gün", "{start} – {end} · {n} день/дня/дней", "{start} – {end} · {n} day(s)"],
    ["Əvvəlcə iş günlərini seçin", "Сначала выберите рабочие дни", "Choose working days first"],
    ["Seçilmiş iş günlərinə əlavə olunur. Sonra hər günü ayrıca dəyişə bilərsiniz.", "Добавится в выбранные рабочие дни. Потом каждый день можно изменить отдельно.", "Added to the selected working days. You can change each day separately later."],
    ["Günlər", "Дни", "Days"],
    ["Bu günlərə sığmır: {days}. Günü seçimdən çıxarın və ya vaxtı dəyişin.", "Не помещается в эти дни: {days}. Снимите день или измените время.", "Doesn't fit these days: {days}. Deselect the day or change the time."],
    ["Fasiləni sil", "Удалить перерыв", "Remove break"],
    ["Saxla · Yadda saxlanıldı", "Сохранить · Сохранено", "Save · Saved"],
    ["Xəta baş verdi. Yenidən cəhd edin", "Произошла ошибка. Попробуйте снова", "Something went wrong. Try again"],
  ];
  const C_COPY = [
    ["Digər günlərə də tətbiq et", "Применить и к другим дням", "Apply to other days too"],
    ["Seçilmiş günlərin saatları və fasilələri bu günlə eyni olacaq", "Часы и перерывы выбранных дней станут такими же", "The selected days get the same hours and breaks"],
  ];
  const C_OFF = [
    ["İstirahət günü əlavə et · İstirahət günü", "Добавить выходной · Выходной", "Add a day off · Day off"],
    ["Gün · Tarix aralığı", "День · Диапазон дат", "Day · Date range"],
    ["Seçilmiş tarixlər · Seçilmiş gün · 17 gün", "Выбранные даты · Выбранный день · 17 дней", "Selected dates · Selected day · 17 days"],
    ["Başlanğıc tarixi keçib — yalnız bitmə tarixini dəyişmək olar", "Начало уже прошло — можно изменить только дату окончания", "The start date has passed — only the end date can change"],
    ["Açıqlama (istəyə görə) · Məs.: Məzuniyyət", "Описание (необязательно) · Напр.: Отпуск", "Description (optional) · E.g.: Vacation"],
    ["Müştərilər bunu görmür", "Клиенты этого не видят", "Clients don't see this"],
    ["Bu tarixlər artıq istirahət günlərinə daxildir", "Эти даты уже входят в выходные", "These dates are already in your days off"],
    ["Ən çox 1 il seçmək olar", "Можно выбрать не больше 1 года", "You can choose up to 1 year"],
    ["Sil · İstirahət günü silinsin?", "Удалить · Удалить выходной?", "Delete · Delete this day off?"],
    ["15 dekabr yenidən iş günü olacaq və müştərilər bu tarixə online qeyd edə biləcək.", "15 декабря снова станет рабочим днём, и клиенты смогут записаться онлайн.", "15 December becomes a working day again and clients can book it online."],
  ];
  const C_CONF = [
    ["Qrafikdən kənar qeydlər", "Записи вне графика", "Appointments outside your schedule"],
    ["{count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın", "{count} запись не попадает / записи не попадают / записей не попадают в новый график. Они не отменены — свяжитесь с клиентами", "{count} appointment falls / appointments fall outside your new schedule. They are not cancelled — contact the clients"],
    ["İstirahət günü · İş saatlarından kənar", "Выходной · Вне рабочих часов", "Day off · Outside working hours"],
    ["Zəng et", "Позвонить", "Call"],
    ["və daha {n} qeyd", "и ещё {n}", "and {n} more"],
    ["Bağla", "Закрыть", "Close"],
  ];
  const C_CAL = [
    ["İstirahət", "Выходной", "Day off"],
    ["İstirahət günləri (легенда месяца)", "Выходные дни", "Days off"],
    ["İstirahət günü — online qeyd bağlıdır. Bu gün üçün 1 qeyd qalıb, o ləğv edilməyib.", "Выходной — онлайн-запись закрыта. На этот день осталась 1 запись, она не отменена.", "Day off — online booking is closed. 1 appointment remains on this day; it is not cancelled."],
  ];

  const schedStates = A
    ? [["data", "Данные + баннер конфликтов"], ["nobanner", "Без конфликтов"], ["empty", "Нет выходных (empty)"], ["loading", "Загрузка"], ["error", "Ошибка загрузки"],
       ["dirty", "Есть изменения (Saxla активна)"], ["validation", "Ошибка: перерыв вне часов"], ["saving", "Сохранение"], ["saved", "Сохранено (тост)"], ["unsaved", "Уход без сохранения"]]
    : [["data", "Данные + баннер конфликтов"], ["nobanner", "Без конфликтов"], ["nobreak", "Общий перерыв не задан (FB-04)"], ["nodays", "Нет рабочих дней: строка выключена (FB-04)"],
       ["empty", "Нет выходных (empty)"], ["loading", "Загрузка"], ["error", "Ошибка загрузки"], ["saved", "Сохранено (тост)"]];

  const screens = [
    { id: "schedule", name: "İş qrafiki", task: "UI-24/31", states: schedStates, render: scheduleScreen, copy: C_SCHED,
      note: A ? "Вариант A: дни раскрыты в списке (как в тексте UI-24). Одна кнопка «Saxla» внизу отправляет все 7 дней. Тап по часам — лист с колесом 15 мин."
        : "Вариант B (рекомендую): неделя — компактный список, вся неделя и «İstirahət günləri» видны на первом экране. Тап по дню — лист редактора дня; «Saxla» в листе сразу отправляет PUT со всеми 7 днями, конфликты показываются сразу после изменения. FB-04: под неделей — строка «Ümumi fasilə» (значение выводится из недели; без рабочих дней строка неактивна)." },
    A ? { id: "editor", name: "Лист: часы / перерыв", task: "UI-24", states: [["hours", "Часы дня (колесо)"], ["add", "Новый перерыв"], ["err", "Перерыв вне часов"]], render: breakSheetA, copy: C_DAY }
      : { id: "day", name: "Редактор дня", task: "UI-24", states: [["default", "По умолчанию"], ["picker", "Колесо времени"], ["addbreak", "Добавление перерыва"], ["three", "3 перерыва (кнопка скрыта)"],
          ["copy", "Применить к Ça–Cü (FB-04)"], ["outside", "Ошибка: вне часов"], ["overlap", "Ошибка: пересечение"], ["order", "Ошибка: начало ≥ конца"], ["off", "День выключен (блок копирования скрыт)"], ["saving", "Сохранение"]],
          render: daySheet, copy: C_DAY.concat(C_COPY),
          note: "FB-04: блок «Digər günlərə də tətbiq et» — чипы 6 других дней (включая выходной), по умолчанию ничего не выбрано. «Saxla» копирует часы и перерывы этого дня в выбранные дни одним PUT. Если день выключен — блок скрыт." },
    A ? null : { id: "common", name: "Общий перерыв (FB-04)", task: "FB-04", states: [["edit", "Есть общий 13:00–14:00 · 5 дней"], ["new", "Не задан: 13:00–14:00, все рабочие дни"], ["picker", "Колесо времени"],
        ["notfit", "Ошибка: не помещается в Cü, Şə"], ["order", "Ошибка: начало ≥ конца"], ["nodays", "Ни один день не выбран"], ["saving", "Сохранение"], ["error", "Ошибка сети"]], render: commonSheet, copy: C_COMMON,
      note: "Строка «Ümumi fasilə» — отдельной карточкой сразу под неделей. Лист: время (колесо 15 мин) + чипы только рабочих дней. «Saxla» добавляет/заменяет перерыв в выбранных днях одним PUT; «Fasiləni sil» — без подтверждения. Не помещается → чипы в ошибке + список дней, «Saxla» неактивна, частичного сохранения нет." },
    { id: "dayoff", name: "Выходной / отпуск", task: "UI-31", states: [["range", "Новый: диапазон"], ["day", "Новый: один день"], ["edit", "Редакт.: идёт сейчас"], ["editfuture", "Редакт.: будущий"],
        ["overlap", "Ошибка: пересечение (сервер)"], ["toolong", "Ошибка: > 1 года"], ["delete", "Подтверждение удаления"], ["saving", "Сохранение"]], render: dayOffSheet, copy: C_OFF,
      note: "Лист на весь экран: календарь месяца с выбором диапазона (тап — начало, тап — конец). В «идёт сейчас» начало заблокировано. После «Saxla» — проверка конфликтов (переход на лист конфликтов)." },
    { id: "conflicts", name: "Лист конфликтов", task: "UI-31", states: [["three", "3 записи"], ["after", "После отмены одной"], ["many", "120 записей (100 + «və daha 20»)"]], render: conflictsSheet, copy: C_CONF,
      note: "Только информирует: отмена/перенос — в деталях записи (тап по строке, UI-25). «Zəng et» — только если у клиента есть телефон. Нет кнопки «скрыть» (D-49)." },
    { id: "calendar", name: "Календарь: отметки выходных", task: "UI-31", states: [["week", "Неделя"], ["month", "Месяц"]], render: calendar, copy: C_CAL,
      note: "Ячейки выходных — штриховка + вторичный цвет; у выбранного дня — пилюля «İstirahət». Подпись «İstirahət» в ячейке недели не помещается (≈45 px), поэтому она — в заголовке дня. Запись на выходной остаётся видна (D-43)." },
  ].filter(Boolean);

  Proto.start({
    title: `«İş qrafiki» · вариант ${VARIANT}`,
    intro: "UI-24 + UI-31 · D-43, D-49 · «сегодня» = 29.11.2026 (bazar). Клики по элементам переключают состояния.",
    screens,
  });
})();
