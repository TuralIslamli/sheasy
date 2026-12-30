/* Checks every view, window, text size, language and name, then writes ../screenshots/fixes-30-12/.
   Run from repo root:  NODE_PATH=$(npm root -g) node docs/design/prototypes/booking-page/fixes-30-12/shots.js */
const fs = require("fs"), path = require("path"), { chromium } = require("playwright");
const URL0 = "file://" + path.join(__dirname, "index.html"), OUT = path.join(__dirname, "../screenshots/fixes-30-12");
const AUDIT = fs.readFileSync(path.join(__dirname, "../../_lib/check.py"), "utf8").match(/AUDIT = r"""([\s\S]*?)"""/)[1].trim().replace("document.getElementById('phone')", "document.body").replace("pr.top + 47", "0");
const NARROW = [[187, 330], [196, 330], [197, 330], [220, 370], [250, 440], [262, 440], [293, 500], [319, 540]], NORMAL = [[320, 568], [360, 640], [375, 664], [390, 664], [393, 700], [430, 780], [440, 800]];
const NAMES = ["Audit Test", "Gülnarə Məhəmmədəliyeva", "beauty_studio_baku_center", "Gülnarə Məhəmmədəliyeva-Hacıbəyova Manikür və Pedikür Studio"];
const measure = ([name, ts]) => {
  const bad = [], $ = (s) => document.querySelector(s), R = (e) => e.getBoundingClientRect(), W = document.documentElement.clientWidth, H = innerHeight, dlg = $("dialog[open]"), root = dlg || $("main");
  if (document.documentElement.scrollWidth > W) bad.push("page +" + (document.documentElement.scrollWidth - W));
  const w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  for (let t; (t = w.nextNode()); ) { if (!t.data.trim() || t.parentElement.closest(".av")) continue; const r = document.createRange(); r.selectNodeContents(t); const box = t.parentElement.closest("button,.chip,.card,.bar,main,dialog"), b = R(box);
    if ([...r.getClientRects()].some((c) => c.left < Math.max(0, b.left) - .5 || c.right > Math.min(W, b.right) + .5)) bad.push("out: " + t.data.trim().slice(0, 30)); }
  const sw = root.querySelector(".sw"), out = {};
  if (sw) { const b = [...sw.children].map(R); if (b.some((r) => r.width < 44 || r.height < 44 || r.left < 0 || r.right > W || r.top !== b[0].top)) bad.push("switch");
    const word = $(".word"); if (word) { const a = R(word), s = R(sw); if (s.top < a.bottom ? s.left - a.right < 8 : Math.abs(s.right - (W - 20)) > 1 || s.top - a.bottom < 4) bad.push("switch place"); out.two = s.top >= a.bottom; } }
  const nm = $(".nm bdi");
  if (nm && !dlg) { const lh = parseFloat(getComputedStyle(nm).lineHeight), lines = Math.round(R(nm).height / lh), cut = nm.scrollHeight > nm.clientHeight + 1, av = R($(".av i")).top < R($(".av")).bottom - 1;
    Object.assign(out, { lines, cut, av, hd: Math.round(R($(".hd")).height), two: R(sw).top >= R($(".back")).bottom - 1 });
    if (W >= 320 ? lines > 3 : cut) bad.push("name lines " + lines + cut); if (name === "Audit Test" && cut) bad.push("Audit Test cut"); if (R($(".back")).width < 44) bad.push("back");
    if (R($(".nm")).left < R($(".back")).right - 1) bad.push("name under back"); if (getComputedStyle($(".hd")).position !== (W < 320 ? "static" : "sticky")) bad.push("hd position"); }
  const bar = $(".bar");
  if (bar && !dlg) { const h = R(bar).height, vis = Math.min(H, R(bar).bottom) - Math.max(0, R(bar).top); Object.assign(out, { bar: Math.round(h), vis: Math.round(vis) }); if (W >= 320 && vis > .4 * H + 1) bad.push("bar covers " + Math.round(vis));
    const cta = R($(".cta")), a = $(".consent a");
    if (a) { const z = getComputedStyle(a, "::after"), r = R(a), up = -parseFloat(z.top), down = -parseFloat(z.bottom); out.zone = Math.round(r.height + up + down); if (out.zone < 44) bad.push("link zone " + out.zone); if (r.top - up < cta.bottom - .5) bad.push("link zone over button"); if (r.bottom + down > R(bar).bottom + .5) bad.push("link zone out of bar");
      out.whole = R($(".consent")).bottom <= H; if (ts === 1 && ((W === 390 && H === 664) || (W === 320 && H === 568)) && !(cta.top > 0 && out.whole)) bad.push("AC9"); }
    scrollTo(0, 1e6); if (R(bar).bottom > H + .5) bad.push("bar end hidden"); scrollTo(0, 0); }
  if (dlg) { const pt = dlg.querySelector(".pt"); pt.scrollTop = 1e6; const c = R($(".close")), last = R(pt.lastElementChild); if (c.width < 44 || c.height < 44 || c.top < 0 || c.right > W || c.bottom > H) bad.push("close"); if (last.bottom > R(pt).bottom) bad.push("text end hidden"); out.ph = Math.round(R($(".ph")).height); out.text = Math.round(R(pt).height); pt.scrollTop = 0; }
  return { bad: [...new Set(bad)], out };
};
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await chromium.launch(), page = await (await b.newContext({ deviceScaleFactor: 2 })).newPage(), errs = [], net = []; let n = 0, fails = 0;
  page.on("pageerror", (e) => errs.push(String(e))); page.on("console", (m) => m.type() === "error" && errs.push(m.text())); page.on("request", (r) => r.url().startsWith("file:") || net.push(r.url()));
  const go = async (o, [width, height]) => { await page.setViewportSize({ width, height }); await page.goto(URL0 + "?" + new URLSearchParams(o)); await page.waitForTimeout(o.view === "policy" ? 220 : 0); };
  for (const size of [...NARROW, ...NORMAL, [1000, 760]]) for (const ts of size[0] < 320 || size[0] > 500 ? [1] : [1, 1.5, 2]) for (const view of ["step1", "step2", "form", "empty", "error", "sending", "policy", "legal"]) for (const lang of ["az", "ru", "en"]) for (const name of view === "policy" || view === "legal" ? NAMES.slice(0, 1) : NAMES) {
    await go({ view, lang, ts, name, theme: n % 2 ? "dark" : "light" }, size); n++;
    const { bad, out } = await page.evaluate(measure, [name, ts]);
    if (name === NAMES[0] && view !== "sending") bad.push(...(await page.evaluate(`(${AUDIT})()`)).contrast.map((x) => "contrast " + x));
    if (bad.length) { fails++; console.log(size.join("x"), ts, view, lang, name.slice(0, 12), bad.join(" | "), JSON.stringify(out)); }
    else if (process.argv.includes("-v") && ((ts === 1 && ["step2", "empty", "policy"].includes(view) && lang !== "en"))) console.log(size.join("x"), view, lang, name.slice(0, 12), JSON.stringify(out));
  }
  // TECH-189: both fields look the same with focus and while sending; the policy closes by the button, Escape and a tap beside it; the form keeps what was typed.
  const look = (id) => page.evaluate((i) => { const f = document.getElementById(i).closest(".fld"), s = getComputedStyle(f); return [s.outlineWidth, s.outlineColor, s.outlineOffset, s.opacity, getComputedStyle(document.getElementById(i)).opacity].join(); }, id);
  for (const theme of ["light", "dark"]) { await go({ view: "form", theme, focus: "n" }, [375, 664]); const a = await look("n"); await page.click(".cc"); if (a !== (await look("p")) || !a.startsWith("2px")) { fails++; console.log("focus look", a, await look("p")); } }
  await go({ view: "sending" }, [375, 664]); if ((await look("n")) !== (await look("p"))) { fails++; console.log("sending look"); }
  await page.click(".consent a", { force: true }); if (await page.locator("dialog[open]").count()) { fails++; console.log("opens while sending"); }
  await go({ view: "form" }, [375, 664]); await page.fill("#n", "Aysel");
  for (const close of [() => page.click(".close"), () => page.keyboard.press("Escape"), () => page.mouse.click(100, 8)]) { await page.click(".consent a"); await close(); if ((await page.locator("dialog[open]").count()) || (await page.inputValue("#n")) !== "Aysel" || !(await page.evaluate("document.activeElement.matches('.consent a')"))) { fails++; console.log("close"); } }
  // By a real tap, so the picture has the focus as after a finger.
  const shot = async (name, o, size) => { await go({ ...o, view: o.view === "policy" ? "form" : o.view }, size); if (o.view === "policy") { await page.click(".consent a"); await page.waitForTimeout(220); } await page.screenshot({ path: path.join(OUT, name + ".png") }); };
  const A = NAMES[1];
  for (const lang of ["az", "ru", "en"]) for (const [w, h] of [[197, 330], [262, 440], [320, 568], [375, 664], [393, 700], [430, 780]]) for (const view of ["form", "policy"]) await shot(`${view}_${w}_${lang}`, { view, lang, name: A }, [w, h]);
  for (const [w, h] of [[197, 330], [262, 440], [320, 568], [375, 664]]) { await shot(`empty_${w}_ru`, { view: "empty", lang: "ru", name: A }, [w, h]); await shot(`step1_${w}_ru`, { view: "step1", lang: "ru", name: A }, [w, h]); await shot(`step2_${w}_long`, { view: "step2", name: NAMES[3] }, [w, h]); await shot(`legal_${w}_ru`, { view: "legal", lang: "ru" }, [w, h]); }
  for (const f of ["n", "p"]) await shot(`focus_${f}_375`, { view: "form", focus: f }, [375, 664]);
  for (const v of ["form", "policy", "error", "sending"]) await shot(`${v}_375_dark`, { view: v, theme: "dark" }, [375, 664]);
  await shot("error_375", { view: "error", focus: "p" }, [375, 664]); await shot("sending_375", { view: "sending" }, [375, 664]); await shot("policy_1000", { view: "policy" }, [1000, 760]);
  await shot("form_320_text200", { view: "form", ts: 2 }, [320, 568]); await shot("policy_320_text200", { view: "policy", ts: 2, lang: "ru" }, [320, 568]);
  await go({ view: "form", lang: "ru", name: A }, [197, 330]); await page.screenshot({ path: path.join(OUT, "form_197_ru_full.png"), fullPage: true });
  await page.setViewportSize({ width: 390, height: 844 }); await page.goto(URL0); if (await page.evaluate("document.documentElement.scrollWidth > 390")) { fails++; console.log("demo page is wide"); }
  await b.close(); console.log(`${n} views, ${fails} problems, ${errs.length} errors, ${net.length} requests`, errs.slice(0, 3)); process.exit(fails || errs.length || net.length ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
