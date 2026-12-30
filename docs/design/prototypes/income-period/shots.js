/* Checks every view of index.html (console errors, 44 pt targets, AA contrast, cut or overflowing text) and writes screenshots/.
   Run from repo root:  NODE_PATH=$(npm root -g) node docs/design/prototypes/income-period/shots.js [--quick] */
const fs = require("fs"), path = require("path"), assert = require("assert"), { chromium } = require("playwright");
const HERE = __dirname, URL0 = "file://" + path.join(HERE, "index.html");
const AUDIT = fs.readFileSync(path.join(HERE, "../_lib/check.py"), "utf8").match(/AUDIT = r"""([\s\S]*?)"""/)[1].trim();
const VIEWS = { a: ["home", "sheet", "dates", "pick", "long"], b: ["cal", "month", "prev", "dates", "long"], c: ["home", "full", "day", "month", "prev", "week", "first", "pick", "dates", "years", "long"] };
const CUT = `(() => { const pr = document.getElementById("phone").getBoundingClientRect(), out = [];
  document.querySelectorAll("#phone *").forEach((e) => { if (e.closest(".homebar,.statusbar,.nav,svg") || !e.textContent.trim()) return;
    const r = e.getBoundingClientRect(); if (!r.width) return;
    if (r.right > pr.right + .5 || r.left < pr.left - .5 || (e.scrollWidth > e.clientWidth + 1 && getComputedStyle(e).display !== "inline" && !e.closest(".appbar")))
      out.push("[cut] " + (e.className || e.tagName) + ": " + e.textContent.trim().slice(0, 30)); });
  return out; })()`;
(async () => {
  const b = await chromium.launch(), ctx = await b.newContext({ viewport: { width: 440, height: 940 }, deviceScaleFactor: 2 }), page = await ctx.newPage();
  const errs = [], net = []; let bad = 0, n = 0;
  page.on("console", (m) => ["error", "assert"].includes(m.type()) && errs.push(m.text()));
  page.on("pageerror", (e) => errs.push(String(e)));
  page.on("request", (r) => r.url().startsWith("file:") || net.push(r.url()));
  const go = (v, view, g = {}) => page.goto(`${URL0}?${new URLSearchParams({ solo: v, view, ...g })}`);
  const shot = (name) => page.locator("#phone").screenshot({ path: path.join(HERE, "screenshots", name + ".png") });
  const quick = process.argv.includes("--quick");
  // Day cells are 44 high and a seventh of the sheet wide (40 at 320), as in «İstirahət günləri» and «Təqvim» of the app: not counted here.
  // A and B are history: checked at 320, light.
  for (const v in VIEWS) for (const view of VIEWS[v]) for (const data of v === "c" ? ["ok", "loading", "empty", "zero", "big", "stale", "offline"] : ["ok", "loading", "empty", "offline"]) for (const theme of quick || v !== "c" ? ["light"] : ["dark", "light"])
    for (const w of quick || v !== "c" ? [320] : [320, 375, 430]) for (const ts of [1, 1.3, 2]) for (const lang of quick ? [0, 1] : [0, 1, 2]) {
      await go(v, view, { data, theme, w, ts, lang }); n++;
      const r = await page.evaluate(`(${AUDIT})()`);
      for (const x of [...r.touch.filter((t) => !/^\d+\s\D+ \d+x44$/.test(t)).map((t) => "[touch] " + t), ...r.contrast.map((t) => "[contrast] " + t), ...(await page.evaluate(CUT))]) { bad++; console.log(v, view, data, theme, w, ts, lang, "->", x); }
    }
  for (const v in VIEWS) {
    for (const view of VIEWS[v]) for (const theme of ["dark", "light"]) { await go(v, view, { theme }); await shot(`${v}_${view}_375_${theme}`); }
    const main = { a: "sheet", b: "cal", c: "month" }[v];
    if (v === "c") for (const data of ["zero", "big", "stale"]) for (const view of ["home", "month"]) { await go(v, view, { data }); await shot(`${v}_${view}_${data}_375_dark`); }
    for (const data of ["loading", "empty", "offline"]) { await go(v, main, { data }); await shot(`${v}_${main}_${data}_375_dark`); }
  }
  for (const view of ["home", "week", "month", "dates", "pick"]) {
    await go("c", view, { w: 320 }); await shot(`c_${view}_320_dark`);
    for (const w of [320, 375]) { await go("c", view, { w, ts: 2, theme: "light" }); await shot(`c_${view}_${w}_text200_light`); }
  }
  await go("c", "home", { data: "offline" }); await shot("c_home_offline_375_dark");
  await page.setViewportSize({ width: 1320, height: 1000 });
  await page.goto(URL0);
  for (const j of ["a:sheet", "c:month"]) await page.click(`[data-jump="${j}"]`);
  await page.screenshot({ path: path.join(HERE, "screenshots/all_variants.png"), fullPage: true });

  // The main path of each variant by real taps.
  const tap = (k, sel) => page.click(`[data-phone="${k}"] ${sel}`);
  const text = async (k) => (await page.innerText(`[data-phone="${k}"]`)).replace(/\u00a0/g, " ");
  await page.goto(URL0);
  await tap("a", '[data-act="view:sheet"]'); await tap("a", ".pick");
  await tap("b", '[data-act="grid"]'); await tap("b", '[data-act="open"]');
  await tap("c", '[data-act="screen"]'); await tap("c", '[data-act="seg:dates"]');
  assert(await page.isEnabled('[data-phone="c"] .sh-foot button')); // it always shows what the fields say
  await tap("c", '.sheet .d[aria-label^="15"]'); await tap("c", '[data-act="apply"]'); // one tap = one day
  assert((await text("c")).includes("1 gün")); await tap("c", '[data-act="seg:week"]'); await tap("c", '[data-act="seg:dates"]');
  assert.equal(await page.locator('[data-phone="c"] .sheet .d[aria-pressed="true"]').count(), 1); // the last own period is back
  for (const k of "abc") for (const d of ["25", "21", "30"]) await tap(k, `.sheet .d[aria-label^="${d}"]`); // an earlier second tap starts over
  await tap("c", '[data-act="apply"]');
  for (const k of "abc") { const t = await text(k); assert(t.includes("21 – 30 dekabr") && t.includes("10 gün"), t); }
  await tap("c", '[data-act="seg:month"]'); await tap("c", '[data-act="step:-1"]');
  assert((await text("c")).includes("Noyabr 2026"));
  for (const [jump, sel] of [["first", '[data-act="step:-1"]'], ["month", '[data-act="step:1"]']]) { await page.click(`[data-jump="c:${jump}"]`); assert.equal(await page.locator(`[data-phone="c"] ${sel}`).count(), 0); }
  await page.click('[data-jump="c:home"]'); await tap("c", '[data-act="screen:day"]'); assert((await text("c")).includes("Bu gün, 30 dekabr"));
  // Home: how far the income card moves the first appointment, and the height of the card.
  for (const view of ["home", "full"]) for (const w of [320, 375]) for (const ts of [1, 1.3, 2]) {
    await go("c", view, { w, ts });
    console.log("home", view, w, ts, JSON.stringify(await page.evaluate(`(() => { const y = (s) => document.querySelector(s).getBoundingClientRect(), c = y(".inc"), a = y(".appt"), s = document.querySelector(".scroll").scrollTop; return { card: c.height, tiles: y(".tiles2").top + s, first: a.top + s, firstWithoutCard: a.top + s - c.height - 12 }; })()`)));
  }
  // Smallest size a sum of 60 000 000 is shrunk to.
  for (const view of ["home", "month"]) for (const w of [320, 375]) for (const ts of [1, 1.3, 2]) {
    await go("c", view, { w, ts, data: "big" });
    console.log("fit", view, w, ts, await page.evaluate(`[...document.querySelectorAll("#phone [data-fit]")].map((e) => getComputedStyle(e).fontSize).join(" ")`), await page.evaluate(`getComputedStyle(document.querySelector("#phone [data-fitgroup] button") || document.body).fontSize`));
  }
  // At phone width the demo page itself must not scroll sideways.
  await page.setViewportSize({ width: 390, height: 844 });
  assert((await page.evaluate("document.documentElement.scrollWidth")) <= 390, "demo page is wider than the phone");
  await b.close();
  console.log(`${n} views, ${bad} problems, ${errs.length} console errors, ${net.length} network requests`, errs.slice(0, 3), net.slice(0, 3));
  process.exit(bad || errs.length || net.length ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
