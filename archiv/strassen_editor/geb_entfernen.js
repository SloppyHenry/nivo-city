// Gebäude entfernen (Gebäude-Panel, Modus „Entfernen“): eigene und vom Generator gesetzte (orange)
// Gebäude per Klick oder Rechteck wählen, mit Entf oder Knopf entfernen, rückgängig machbar.
// Entfernte Generator-Gebäude stehen als „removed“ (Mittelpunkt) in <plan>.buildings.json; sie zählen
// danach beim Einrasten und Füllen als frei und erscheinen gestrichelt rosa. Das Spiel liest die Datei.
"use strict";

const GebEntfernen = (() => {
  let gew = []; // {art: "eigen"|"gen", i, poly}
  let band = null, ui = null, rueck = [], vor = [];
  const imModus = () => S.werkzeug === "gebaeude" && Gebaeude.modus() === "entfernen";

  Verlauf.registriere("geb_entfernt", {
    leeren() { vor = []; },
    zurueck() { if (rueck.length) { vor.push(Gebaeude.entfernt()); Gebaeude.setzeEntfernt(rueck.pop()); } },
    wiederholen() { if (vor.length) { rueck.push(Gebaeude.entfernt()); Gebaeude.setzeEntfernt(vor.pop()); } },
  });

  function kandidaten() {
    const out = Gebaeude.eintraege().map((e, i) => ({ art: "eigen", i, poly: e.poly }));
    if (S.ebenen.bestand) Gebaeude.bestandAktiv().forEach((p, i) => out.push({ art: "gen", i, poly: p }));
    return out;
  }
  const gleich = (a, b) => a.art === b.art && (a.art === "eigen" ? a.i === b.i : a.poly === b.poly);
  const box = (p) => [Math.min(...p.map((q) => q[0])), Math.min(...p.map((q) => q[1])), Math.max(...p.map((q) => q[0])), Math.max(...p.map((q) => q[1]))];

  function waehle(treffer, mehr) {
    if (!mehr) gew = [];
    for (const t of treffer) {
      const k = gew.findIndex((x) => gleich(x, t));
      if (k >= 0) { if (mehr) gew.splice(k, 1); } else gew.push(t);
    }
    zeigen(); zeichnen();
  }

  function runter(p, shift) { band = { a: p, b: p, shift }; }

  function hoch() {
    if (!band) return;
    const b = band; band = null;
    const gross = Kurven.dist(b.a, b.b) * karte.skala > 6;
    const r = [Math.min(b.a[0], b.b[0]), Math.min(b.a[1], b.b[1]), Math.max(b.a[0], b.b[0]), Math.max(b.a[1], b.b[1])];
    const ks = kandidaten();
    let treffer;
    if (gross) treffer = ks.filter((t) => { const m = Gebaeude.mitte(t.poly); return m[0] >= r[0] && m[0] <= r[2] && m[1] >= r[1] && m[1] <= r[3]; });
    else {
      const t = [...ks].reverse().find((k) => Bepf.pointInPoly(b.b, k.poly));
      treffer = t ? [t] : [];
    }
    waehle(treffer, b.shift);
  }

  function entfernen() {
    entferneListe(gew);
    gew = [];
    zeigen();
  }

  // Kandidaten (aus kandidaten()) entfernen; generierte werden als „removed“ gemerkt.
  function entferneListe(gew) {
    if (!gew.length) return;
    const eigene = gew.filter((x) => x.art === "eigen").map((x) => x.i);
    const gen = gew.filter((x) => x.art === "gen");
    if (gen.length) {
      rueck.push(Gebaeude.entfernt());
      const neu = [...Gebaeude.entfernt(), ...gen.map((x) => { const m = Gebaeude.mitte(x.poly); return { x: Math.round(m[0] * 100) / 100, z: Math.round(m[1] * 100) / 100 }; })];
      Verlauf.merke("geb_entfernt", `${gen.length} generierte Gebäude entfernt`);
      Gebaeude.setzeEntfernt(neu);
    }
    if (eigene.length) Gebaeude.entferneMehrere(eigene, `${eigene.length} eigene Gebäude entfernt`);
    meldung(`${gew.length} Gebäude entfernt`);
  }

  function zeigen() {
    if (!ui) return;
    ui.hidden = !imModus();
    if (ui.hidden) return;
    const eig = gew.filter((x) => x.art === "eigen").length;
    ui.innerHTML = gew.length
      ? `<p><b>${gew.length} Gebäude gewählt</b> (${eig} eigene, ${gew.length - eig} generierte)</p><div class="zeile"><button id="ge-weg" class="primaer">Entfernen (Entf)</button><button id="ge-nix">Auswahl aufheben</button></div>`
      : `<p class="leise">Noch nichts gewählt. Zieh ein Rechteck oder klick ein Gebäude (orange = vom Generator).</p>`;
    const w = ui.querySelector("#ge-weg"); if (w) w.onclick = entfernen;
    const n = ui.querySelector("#ge-nix"); if (n) n.onclick = () => { gew = []; zeigen(); zeichnen(); };
  }

  function poly(c, p) {
    c.beginPath(); p.forEach((q, i) => (i ? c.lineTo(q[0], q[1]) : c.moveTo(q[0], q[1]))); c.closePath();
  }

  function vorschau() {
    if (S.werkzeug !== "gebaeude") return;
    const c = karte.ctx;
    c.save();
    if (S.ebenen.bestand && Gebaeude.entfernt().length) {
      c.setLineDash([4 / karte.skala, 3 / karte.skala]); c.strokeStyle = FARBE.NEON_PINK; c.lineWidth = 1 / karte.skala;
      const weg = Gebaeude.entfernt();
      for (const p of Gebaeude.bestand()) {
        const m = Gebaeude.mitte(p);
        if (weg.some((r) => Math.hypot(m[0] - r.x, m[1] - r.z) <= 1)) { poly(c, p); c.stroke(); }
      }
      c.setLineDash([]);
    }
    if (imModus()) {
      c.strokeStyle = FARBE.NEON_YELLOW; c.lineWidth = 3 / karte.skala;
      for (const x of gew) { poly(c, x.poly); c.stroke(); }
      if (band && Kurven.dist(band.a, band.b) * karte.skala > 6) {
        c.setLineDash([6 / karte.skala, 4 / karte.skala]); c.lineWidth = 1.5 / karte.skala;
        c.strokeRect(band.a[0], band.a[1], band.b[0] - band.a[0], band.b[1] - band.a[1]);
      }
    }
    c.restore();
  }

  function init() {
    ui = document.createElement("div");
    ui.id = "geb-entfernen"; ui.className = "inhalt"; ui.hidden = true;
    document.getElementById("geb-panel").appendChild(ui);
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); if (ui && ui.hidden === imModus()) zeigen(); };
    window.addEventListener("mousemove", (ev) => { if (band) { band.b = Ops.wPunkt(ev); zeichnen(); } });
    window.addEventListener("mouseup", hoch);
    window.addEventListener("keydown", (ev) => {
      if (!imModus() || Ops.imFeld(ev)) return;
      if (ev.key === "Delete" || ev.key === "Backspace") { entfernen(); ev.preventDefault(); ev.stopImmediatePropagation(); }
      else if (ev.key === "Escape") { gew = []; zeigen(); zeichnen(); }
    }, true);
  }
  window.addEventListener("load", init);
  return { runter, kandidaten, entferneListe };
})();
