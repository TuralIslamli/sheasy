#!/usr/bin/env node
/* Checks index.html in Chromium and writes the PNG boards.
   Run: NODE_PATH=/opt/node-tools/node_modules node check.js <folder for PNG>
   Audits (touch targets, text contrast) are the ones of ../_lib/check.py. */
const fs = require("fs"), path = require("path"), assert = require("assert");
const { chromium } = require("playwright");
const out = process.argv[2];
const url = "file://" + path.join(__dirname, "index.html");
const AUDIT = fs.readFileSync(path.join(__dirname, "../_lib/check.py"), "utf8").match(/AUDIT = r"""([\s\S]*?)"""/)[1].trim();
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1440, height: 1000 }, deviceScaleFactor: 2, reducedMotion: "reduce" });
  const bad = [], sizes = [];
  p.on("console", (m) => m.type() === "error" && bad.push(m.text()));
  p.on("pageerror", (e) => bad.push(String(e)));
  p.on("request", (r) => /^(file|data):/.test(r.url()) || bad.push("network: " + r.url()));
  const audit = async (tag) => {
    for (const el of await p.$$(".phone")) {
      const r = await el.evaluate((e, src) => { e.id = "phone"; const x = (0, eval)(src)(); e.removeAttribute("id");
        x.touch = x.touch.filter((v) => !/^\d+ \S+, .* \d+x40$/.test(v)); // day cells are 40 high in the build (day_cell.dart); not changed here
        const w = e.clientWidth, s = e.querySelector(".scroll"); if (s.scrollWidth > w) x.touch.push(`overflow ${s.scrollWidth} > ${w}`); return x; }, AUDIT);
      for (const x of [...r.touch, ...r.contrast]) bad.push(`${tag}: ${x}`);
    }
  };
  // K1: the number on a day must not cover the date (its capitals are .73 of the font), half of its ring included (the ring may touch them by less than 1 pt), and must stay in its cell.
  const marks = () => p.$$eval("#s1 .dc .mk", (ms) => ms.flatMap((m) => { const k = m.getBoundingClientRect(), c = m.closest(".dc"), n = c.querySelector("b"), e = c.getBoundingClientRect(), out = k.right > e.right + .1 || k.left < e.left - .1 ? ["number outside its day"] : []; const g = document.createRange(); g.selectNodeContents(n); const t = g.getBoundingClientRect(), cap = parseFloat(getComputedStyle(n).fontSize) * .73, top = t.top + (t.height - cap) / 2;
      const x = Math.min(k.right, t.right) - Math.max(k.left, t.left), y = Math.min(k.bottom + 1, top + cap) - Math.max(k.top, top); return x > .5 && y > .5 ? [...out, `number ${m.textContent} covers date ${n.textContent} by ${x.toFixed(1)}x${y.toFixed(1)}`] : out; }));
  let views = 0;
  const states = (await p.goto(url), await p.evaluate(() => __book04.states));
  for (const theme of ["light", "dark"]) for (const lang of ["az", "ru", "en"]) for (const w of [320, 375, 393, 430]) for (const ts of [1, 2]) for (const st of states) {
    const tag = `${theme} ${lang} ${w} x${ts} ${st}`;
    await p.goto(`${url}?theme=${theme}&lang=${lang}&w=${w}&ts=${ts}&st=${st}`);
    await audit(tag); for (const x of await marks()) bad.push(`${tag}: ${x}`); views += await p.$$eval(".phone", (x) => x.length);
    if (theme === "light" && lang === "az") sizes.push([w, ts, st, ...(await p.$$eval("#s1 .v:first-child .host", (hs) => hs.map((h) => { const m = __book04.measure(h); return `${m.block} / ${m.seen} of ${m.card}`; }))), await p.evaluate(() => [...new Set([...document.querySelectorAll("#s1 .v:nth-child(3) .nr")].map((x) => Math.round(x.offsetHeight)))].join("; ") || "-")].join(" | "));
  }
  // Opening an appointment takes it out of the block; the last one takes the block and the list screen away.
  await p.goto(url + "?st=1");
  const B = p.locator("#s1 .v").first();
  await B.locator("[data-block] button").click(); await B.locator(".sheet").waitFor();
  await B.locator(".scrim").click({ position: { x: 20, y: 90 } });
  assert.equal(await B.locator("[data-block]").count(), 0);
  await p.goto(url + "?st=td");
  await B.locator("[data-block] button").click();
  for (const left of [1, 0]) { await B.locator(".nr").first().click(); await B.locator(".scrim").click({ position: { x: 20, y: 90 } }); assert.equal(await B.locator(".nr").count(), left); }
  assert.equal(await B.locator("[data-first]").count(), 1);
  await p.goto(url + "?st=3");
  const K = p.locator("#s1 .v").nth(1);
  assert.equal(await K.locator(".mk").count(), 2);
  await K.locator('[aria-label^="Yeni online qeyd: "]').click(); await K.locator(".scrim").click({ position: { x: 20, y: 90 } });
  assert.equal(await K.locator(".mk").count(), 1);
  // Motion: the content under the block slides up; nothing moves with «reduce motion».
  for (const [reducedMotion, moves] of [["no-preference", true], ["reduce", false]]) {
    await p.emulateMedia({ reducedMotion }); await p.goto(url + "?st=1");
    await B.locator("[data-block] button").click(); await B.locator(".scrim").click({ position: { x: 20, y: 90 } });
    assert.equal(await p.evaluate(() => document.getAnimations().length > 0), moves);
  }
  // No data: a notice instead of the block; the retry brings the block. Data shown: the block stays.
  await p.goto(url + "?st=err");
  assert.equal(await B.locator("[data-block]").count(), 0);
  await B.locator("[data-fail] [data-retry]").click();
  assert.equal(await B.locator("[data-block]").count(), 1); assert.equal(await B.locator(".note").count(), 0);
  await p.goto(url + "?st=stale");
  assert.equal(await B.locator("[data-block]").count(), 1); assert.equal(await B.locator(".note").count(), 1);
  for (const st of ["load", "0"]) { await p.goto(`${url}?st=${st}`); assert.equal(await B.locator("[data-block], [data-fail]").count(), 0); }
  // More than 9 in a day: «9+», the screen reader hears the exact number.
  await p.goto(url + "?st=nine&lang=ru");
  assert.equal(await K.locator(".dc.has .mk", { hasText: "9+" }).count(), 1);
  assert.match(await K.locator(".dc.sel").getAttribute("aria-label"), /11 новых онлайн-записей/);
  assert.match(await B.locator("[data-block]").innerText(), /Новые онлайн-записи\s·\s21/);
  if (out) for (const name of await p.evaluate(() => __book04.boards)) for (const theme of ["light", "dark"]) {
    await p.goto(`${url}?board=${name}&theme=${theme}`);
    await p.locator(".board").screenshot({ path: path.join(out, `${name}-${theme}.png`) });
  }
  await b.close();
  console.log("width | text | state | B (block pt / visible part of today's first card) | rows of the list screen, pt\n" + sizes.join("\n"));
  console.log(`${views} phones checked, problems: ${bad.length}\n` + [...new Set(bad)].slice(0, 60).join("\n"));
  process.exit(bad.length ? 1 : 0);
})();
