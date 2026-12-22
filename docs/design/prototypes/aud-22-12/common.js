/* Shared pieces for AUD 22.12 pages: Home mock (today = 22.12.2026, çərşənbə axşamı). Mock data only. */
(function () {
  "use strict";
  const { ic, money, initials } = Proto;
  const TODAY = [
    { c: "Günay Rzayeva", s: "Manikür + gel-lak", t: "12:00 – 13:30", p: 60 },
    { c: "Səbinə Quliyeva", s: "Manikür", t: "16:00 – 16:45", p: 30 },
  ];
  const card = (a) => `<div class="card row mt3" style="align-items:flex-start"><span class="avatar">${initials(a.c)}</span>
    <span class="col grow"><span class="t-titleSm ellipsis">${a.c}</span><span class="t-bodyMd muted">${a.s}</span>
    <span class="t-labelSm accent row mt1" style="gap:4px">${ic("clock").replace("<svg", '<svg style="width:14px;height:14px"')}${a.t}</span></span></div>`;
  // o: { fab: "v-cur"|"v-a"|..., pressed, block: html after greeting, sum: completed sum, count, toast }
  window.AudHome = (o = {}) => {
    const greet = `<div class="row" style="min-height:64px;margin-top:4px"><span class="avatar">AM</span><span class="col grow"><span class="t-labelSm muted">Sabahınız xeyir,</span><span class="t-titleLg">Aynur M.</span></span>
      <button class="iconbtn raised" aria-label="Tema">${ic("sun")}</button></div>`;
    const tiles = `<div class="row mt3" style="align-items:stretch">
      <div class="card grow"><span class="plate">${ic("clipboard")}</span><div class="t-labelSm muted mt3">Qeydlər</div><div class="t-titleXl tile-v">${o.count ?? 3}</div></div>
      <div class="card grow"><span class="plate ok">${ic("wallet")}</span><div class="t-labelSm muted mt3">Məbləğ</div><div class="t-titleXl tile-v">${money(o.sum ?? 0)}</div></div></div>`;
    let nav = Proto.nav("home").replace('class="fab"', `class="fab ${o.fab || "v-a"}${o.pressed ? " pressed" : ""}"`);
    return `${Proto.statusbar()}<div class="scroll">${greet}${o.block || ""}<div class="section"><h2 class="t-labelLg muted" style="padding:0 4px">Bu gün</h2>${tiles}</div>
      <div class="section"><h2 class="t-labelLg muted" style="padding:0 4px;margin-bottom:0">Gözləyən qeydlər</h2>${TODAY.map(card).join("")}</div></div>${nav}${o.toast || ""}`;
  };
})();
