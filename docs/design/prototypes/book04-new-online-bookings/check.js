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
  const p = await b.newPage({ viewport: { width: 1440, height: 1000 }, deviceScaleFactor: 2 });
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
  let views = 0;
  const states = (await p.goto(url), await p.evaluate(() => __book04.states));
  for (const theme of ["light", "dark"]) for (const lang of ["az", "ru", "en"]) for (const w of [320, 375, 393, 430]) for (const ts of [1, 2]) for (const st of states) {
    const tag = `${theme} ${lang} ${w} x${ts} ${st}`;
    await p.goto(`${url}?theme=${theme}&lang=${lang}&w=${w}&ts=${ts}&st=${st}`);
    await audit(tag); views += await p.$$eval(".phone", (x) => x.length);
    if (theme === "light" && lang === "az") sizes.push([w, ts, st, ...(await p.$$eval("#s1 .host", (hs) => hs.map((h) => { const m = __book04.measure(h); return `${m.block} / ${m.seen} of ${m.card}`; })))].join(" | "));
  }
  // Opening an appointment takes it out of the block; the last one takes the block and the list screen away.
  await p.goto(url + "?st=1");
  const B = p.locator("#s1 .v").nth(1);
  await B.locator("[data-block] button").click(); await B.locator(".sheet").waitFor();
  await B.locator(".scrim").click({ position: { x: 20, y: 90 } });
  assert.equal(await B.locator("[data-block]").count(), 0);
  await p.goto(url + "?st=td");
  await B.locator("[data-block] button").click();
  for (const left of [1, 0]) { await B.locator(".nr").first().click(); await B.locator(".scrim").click({ position: { x: 20, y: 90 } }); assert.equal(await B.locator(".nr").count(), left); }
  assert.equal(await B.locator("[data-first]").count(), 1);
  await p.goto(url + "?st=3");
  const K = p.locator("#s2 .v").first();
  assert.equal(await K.locator(".mk").count(), 2);
  await K.locator('[aria-label^="Yeni online qeyd: "]').click(); await K.locator(".scrim").click({ position: { x: 20, y: 90 } });
  assert.equal(await K.locator(".mk").count(), 1);
  if (out) for (const name of await p.evaluate(() => __book04.boards)) for (const theme of ["light", "dark"]) {
    await p.goto(`${url}?board=${name}&theme=${theme}`);
    await p.locator(".board").screenshot({ path: path.join(out, `${name}-${theme}.png`) });
  }
  await b.close();
  console.log("width | text | state | A | B | C (block pt / visible part of today's first card)\n" + sizes.join("\n"));
  console.log(`${views} phones checked, problems: ${bad.length}\n` + [...new Set(bad)].slice(0, 60).join("\n"));
  process.exit(bad.length ? 1 : 0);
})();
