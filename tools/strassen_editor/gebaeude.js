// Werkzeug „Gebäude“: Modelle aus dem Katalog setzen, löschen, per Rechteck auffüllen.
// Einrast- und Geometrielogik liegt in Godot (gebaeude_api.py); hier nur Bedienung und Anzeige.
"use strict";
const Gebaeude = (() => {
  let katalog = {}, eintraege = [], tab = null, gewaehlt = [];
  let modus = "platzieren", turn = 0, geist = null, anfrage = false, wartend = null;
  let entfernt = [], rechteck = null, leertaste = false, shift = false, rueck = [], vor = [], blinkBis = 0;
  const el = (id) => document.getElementById(id);
  const aktiv = () => S.werkzeug === "gebaeude";
  const api = (pfad, daten) => fetch("/api/gebaeude" + pfad, daten
    ? { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(daten) } : undefined)
    .then((r) => r.json());
  const bildUrl = (k) => "/api/gebaeude/bild/" + k.replace("/", "__") + ".png";

  const CSS = `
  #geb-inhalt .reiter { display:flex; flex-wrap:wrap; gap:4px; margin-bottom:8px; }
  #geb-inhalt .reiter button { padding:3px 8px; font-size:11px; }
  #geb-inhalt .reiter button.aktiv, #geb-inhalt .modus button.aktiv { color:var(--cyan); border-color:var(--cyan); background:rgba(34,231,255,.1); }
  #geb-inhalt .modus { display:flex; gap:6px; margin-bottom:8px; }
  #geb-inhalt .modus button { flex:1; }
  #geb-inhalt .kacheln { display:grid; grid-template-columns:repeat(3,1fr); gap:6px; max-height:300px; overflow-y:auto; }
  #geb-inhalt .kachel { background:rgba(7,4,15,.6); border:1px solid var(--curb); border-radius:8px; padding:4px;
    cursor:pointer; text-align:center; transition:all .12s; }
  #geb-inhalt .kachel:hover { border-color:var(--violet); }
  #geb-inhalt .kachel.gew { border-color:var(--cyan); box-shadow:0 0 10px rgba(34,231,255,.45); background:rgba(34,231,255,.1); }
  #geb-inhalt .kachel img { width:100%; aspect-ratio:1; object-fit:contain; image-rendering:pixelated; display:block; }
  #geb-inhalt .kachel span { display:block; font-size:9.5px; line-height:1.2; word-break:break-all; color:var(--hell); }
  #geb-inhalt .fuss { display:flex; justify-content:space-between; align-items:center; margin-top:8px; }`;

  function zeichneKacheln() {
    const wo = el("geb-kacheln");
    if (!wo) return;
    wo.innerHTML = "";
    for (const k of katalog[tab] || []) {
      const d = document.createElement("div");
      d.className = "kachel" + (gewaehlt.includes(k) ? " gew" : "");
      d.title = k;
      d.innerHTML = `<img loading="lazy" src="${bildUrl(k)}" alt=""><span>${k.split("/")[1]}</span>`;
      d.addEventListener("click", (ev) => {
        if (ev.ctrlKey || ev.metaKey || ev.shiftKey) {
          gewaehlt = gewaehlt.includes(k) ? gewaehlt.filter((x) => x !== k) : [...gewaehlt, k];
        } else gewaehlt = [k];
        geist = null; zeichneKacheln(); zaehler(); zeichnen();
      });
      wo.appendChild(d);
    }
  }

  function zaehler() {
    const z = el("geb-zaehler");
    if (z) z.textContent = `${eintraege.length} Gebäude · ${gewaehlt.length} gewählt`;
    const hilfe = el("geb-hilfe");
    if (hilfe) hilfe.innerHTML = modus === "platzieren"
      ? "Orange = schon bebaut (Generator) · <kbd>Klick</kbd> setzen · <kbd>R</kbd> oder <kbd>Alt</kbd>+<kbd>Rad</kbd> drehen · <kbd>Shift</kbd> freies Raster · <kbd>Rechtsklick</kbd> löschen"
      : modus === "entfernen"
        ? "<kbd>Klick</kbd> oder Rechteck ziehen wählt (auch orange, vom Generator) · <kbd>Shift</kbd> fügt hinzu · <kbd>Entf</kbd> entfernt"
      : modus === "aendern"
        ? "<kbd>Klick</kbd> wählt ein Gebäude · <kbd>R</kbd> oder <kbd>Alt</kbd>+<kbd>Rad</kbd> dreht es · „Ähnliches“ tauscht gegen gleich große"
        : "Rechteck ziehen: füllt die Fläche mit den gewählten Modellen. <kbd>Esc</kbd> bricht ab.";
    document.querySelectorAll("#geb-inhalt .modus button").forEach((b) =>
      b.classList.toggle("aktiv", b.dataset.modus === modus));
  }

  function baueUi(daten) {
    katalog = daten.katalog || {};
    eintraege = daten.eintraege || [];
    entfernt = daten.entfernt || [];
    tab = Object.keys(katalog)[0] || null;
    const wo = el("geb-inhalt");
    wo.innerHTML = `<div class="modus"><button data-modus="platzieren">Platzieren</button><button data-modus="auffuellen">Auffüllen</button><button data-modus="aendern">Ändern</button><button data-modus="entfernen">Entfernen</button></div>
      <div class="reiter" id="geb-reiter"></div><div class="kacheln" id="geb-kacheln"></div>
      <p class="hilfe" id="geb-hilfe" style="margin-top:8px"></p>
      <div class="fuss"><small id="geb-zaehler"></small><button id="geb-rueck">Rückgängig</button></div>`;
    wo.querySelectorAll(".modus button").forEach((b) => b.addEventListener("click", () => {
      modus = b.dataset.modus; geist = null; rechteck = null; zaehler(); zeichnen();
    }));
    const reiter = el("geb-reiter");
    for (const t of Object.keys(katalog)) {
      const b = document.createElement("button");
      b.textContent = Begriffe.ordner(t);
      b.title = t;
      b.addEventListener("click", () => {
        tab = t; reiter.querySelectorAll("button").forEach((x) => x.classList.toggle("aktiv", x === b)); zeichneKacheln();
      });
      b.classList.toggle("aktiv", t === tab);
      reiter.appendChild(b);
    }
    el("geb-rueck").addEventListener("click", () => rueckgaengig());
    zeichneKacheln(); zaehler(); zeichnen();
  }

  const strip = (e) => ({ key: e.key, x: e.x, z: e.z, rot: e.rot });
  function speichern() {
    api("/speichern", { placements: eintraege.map(strip), removed: entfernt }).catch(() => meldung("Gebäude konnten nicht gespeichert werden. Läuft der Editor-Server noch?", true));
  }
  function aendere(neu, text) {
    rueck.push(eintraege); eintraege = neu; if (rueck.length > 50) rueck.shift();
    Verlauf.merke("gebaeude", text);
    speichern(); zaehler(); zeichnen(); meldung(text);
  }
  function tausche(von, nach) {
    nach.push(eintraege); eintraege = von.pop(); speichern(); zaehler(); zeichnen();
  }
  Verlauf.registriere("gebaeude", {
    leeren() { vor = []; },
    zurueck() { if (rueck.length) tausche(rueck, vor); },
    wiederholen() { if (vor.length) tausche(vor, rueck); },
  });

  const wPunkt = (ev) => { const r = karte.canvas.getBoundingClientRect(); return karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top); };
  const nah = (p, poly) => poly.some((q) => Math.abs(q[0] - p[0]) < 150 && Math.abs(q[1] - p[1]) < 150);
  const taken = (p) => eintraege.filter((e) => nah(p, e.poly)).map((e) => e.poly);

  function inPoly(p, poly) {
    let in_ = false;
    for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      const [xi, zi] = poly[i], [xj, zj] = poly[j];
      if ((zi > p[1]) !== (zj > p[1]) && p[0] < ((xj - xi) * (p[1] - zi)) / (zj - zi) + xi) in_ = !in_;
    }
    return in_;
  }

  function frageGeist(p) {
    if (modus !== "platzieren" || !gewaehlt.length) return;
    if (anfrage) { wartend = p; return; }
    anfrage = true;
    api("/einrasten", { key: gewaehlt[0], x: p[0], z: p[1], turn: turn * 90, frei: shift, taken: taken(p) })
      .then((r) => { geist = r && r.poly ? r : null; })
      .catch(() => { geist = null; })
      .finally(() => {
        anfrage = false; zeichnen();
        if (wartend) { const w = wartend; wartend = null; frageGeist(w); }
      });
  }

  function dreheGeist(d) { turn = (turn + d + 4) % 4; if (S.maus) frageGeist(S.maus); }

  function setzen() {
    if (!gewaehlt.length) { meldung("Wähle zuerst rechts ein Gebäude aus.", true); return; }
    if (!geist || !geist.free) {
      meldung("Hier nicht: ragt auf die Straße oder in ein Gebäude", true);
      blinkBis = Date.now() + 700; zeichnen(); return;
    }
    aendere([...eintraege, { key: gewaehlt[0], x: geist.pos[0], z: geist.pos[1], rot: geist.rot, poly: geist.poly }], "Gebäude gesetzt");
    geist = null; frageGeist(S.maus || [0, 0]);
  }

  function loeschen(p) {
    for (let i = eintraege.length - 1; i >= 0; i--) {
      if (inPoly(p, eintraege[i].poly)) {
        aendere(eintraege.filter((_, j) => j !== i), "Gebäude gelöscht"); return;
      }
    }
  }

  function auffuellen(a, b) {
    if (!gewaehlt.length) { meldung("Wähle zuerst rechts ein Gebäude aus.", true); return; }
    if (Math.abs(a[0] - b[0]) < 3 || Math.abs(a[1] - b[1]) < 3) { meldung("Fläche zu klein – zieh ein größeres Rechteck.", true); return; }
    meldung("Fülle auf …");
    const area = [a, [b[0], a[1]], b, [a[0], b[1]]];
    api("/auffuellen", { area, keys: gewaehlt, taken: taken([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]).concat(eintraege.map((e) => e.poly)) })
      .then((r) => {
        const neu = r.eintraege || [];
        if (!neu.length) { meldung("In diese Fläche passt kein Gebäude.", true); return; }
        aendere([...eintraege, ...neu], `${neu.length} Gebäude aufgefüllt`);
      }).catch(() => meldung("Auffüllen ging nicht. Läuft Godot? Nochmal versuchen.", true));
  }

  function runter(ev) {
    if (!aktiv() || ev.button === 1) return;
    const p = wPunkt(ev);
    if (ev.button === 2) { ev.stopImmediatePropagation(); ev.preventDefault(); loeschen(p); return; }
    if (ev.button !== 0 || leertaste) return;
    ev.stopImmediatePropagation(); ev.preventDefault();
    if (modus === "auffuellen") rechteck = [p, p];
    else if (modus === "aendern") GebAendern.klick(p);
    else if (modus === "entfernen") GebEntfernen.runter(p, ev.shiftKey);
    else setzen();
  }
  function bewegen(ev) {
    if (!aktiv() || !karte) return;
    shift = ev.shiftKey;
    const p = wPunkt(ev);
    if (rechteck) rechteck[1] = p; else frageGeist(p);
    zeichnen();
  }
  function hoch() {
    if (!rechteck) return;
    const [a, b] = rechteck; rechteck = null; auffuellen(a, b); zeichnen();
  }

  function taste(ev) {
    const feld = ["INPUT", "SELECT", "TEXTAREA"].includes(ev.target.tagName);
    if (ev.key === " ") leertaste = ev.type === "keydown";
    if (ev.type !== "keydown" || feld) return;
    const k = ev.key.toLowerCase();
    if (k === "g" && !ev.metaKey && !ev.ctrlKey && !ev.altKey) {
      Werkzeuge.setzeWerkzeug("gebaeude"); el("geb-panel").open = true; ev.preventDefault(); return;
    }
    if (!aktiv()) return;
    if (k === "r" && !ev.metaKey && !ev.ctrlKey) {
      if (modus === "aendern") GebAendern.drehen(1); else dreheGeist(1);
      ev.preventDefault();
    }
    else if (k === "escape") { geist = null; rechteck = null; zeichnen(); }
  }

  function polygon(poly, fuell, linie, alpha) {
    const c = karte.ctx;
    c.beginPath(); poly.forEach((q, i) => (i ? c.lineTo(q[0], q[1]) : c.moveTo(q[0], q[1]))); c.closePath();
    c.globalAlpha = alpha; c.fillStyle = fuell; c.fill(); c.globalAlpha = 1;
    c.strokeStyle = linie; c.lineWidth = 1.2 / karte.skala; c.stroke();
  }
  function zeichneAlles() {
    const c = karte.ctx;
    c.save();
    if (S.ebenen.bestand) for (const poly of bestandAktiv()) polygon(poly, FARBE.NEON_ORANGE, FARBE.NEON_ORANGE, 0.25);
    if (S.ebenen.eigene) for (const e of eintraege) polygon(e.poly, FARBE.NEON_CYAN, FARBE.NEON_CYAN, 0.35);
    if (aktiv() && geist) {
      const ok = geist.free;
      polygon(geist.poly, ok ? FARBE.NEON_GREEN : FARBE.NEON_PINK, ok ? FARBE.NEON_GREEN : FARBE.NEON_PINK, 0.4);
      if (blinkBis > Date.now()) {
        polygon(geist.poly, FARBE.NEON_PINK, FARBE.NEON_PINK, Math.floor(Date.now() / 120) % 2 ? 0.9 : 0.3);
        setTimeout(zeichnen, 120);
      }
    }
    if (aktiv() && rechteck) {
      const [a, b] = rechteck;
      c.setLineDash([6 / karte.skala, 4 / karte.skala]); c.strokeStyle = FARBE.NEON_YELLOW; c.lineWidth = 1.5 / karte.skala;
      c.strokeRect(a[0], a[1], b[0] - a[0], b[1] - a[1]);
    }
    c.restore();
  }

  let bestand = [];
  const mitte = (p) => [p.reduce((a, q) => a + q[0], 0) / p.length, p.reduce((a, q) => a + q[1], 0) / p.length];
  const istEntfernt = (poly) => { const c = mitte(poly); return entfernt.some((r) => Math.hypot(c[0] - r.x, c[1] - r.z) <= 1); };
  let cacheE = null, cacheB = null, cacheL = [];
  function bestandAktiv() {
    if (!entfernt.length) return bestand;
    if (cacheE !== entfernt || cacheB !== bestand) { cacheE = entfernt; cacheB = bestand; cacheL = bestand.filter((p) => !istEntfernt(p)); }
    return cacheL;
  }
  function init() {
    const stil = document.createElement("style"); stil.textContent = CSS; document.head.appendChild(stil);
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); zeichneAlles(); };
    const c = karte.canvas;
    c.addEventListener("mousedown", runter, true);
    c.addEventListener("contextmenu", (ev) => { if (aktiv()) ev.preventDefault(); }, true);
    window.addEventListener("mousemove", bewegen);
    window.addEventListener("mouseup", hoch);
    window.addEventListener("keydown", taste, true);
    window.addEventListener("keyup", taste, true);
    api("/bestand", {}).then((r) => { bestand = r.bestand || []; zeichnen(); }).catch(() => {});
    api("").then(baueUi).catch(() => { el("geb-inhalt").innerHTML = '<p class="leise">Gebäude-Katalog nicht erreichbar</p>'; });
  }
  window.addEventListener("load", init);
  return {
    anzahl: () => eintraege.length,
    schluessel: () => Object.values(katalog).flat(),
    polys: () => eintraege.map((e) => e.poly),
    ergaenze: (neu, text) => aendere([...eintraege, ...neu], text),
    eintraege: () => eintraege,
    bestand: () => bestand, bestandAktiv, mitte,
    entfernt: () => entfernt,
    setzeEntfernt: (l) => { entfernt = l; speichern(); zeichnen(); },
    entferneMehrere: (idx, text) => aendere(eintraege.filter((_, k) => !idx.includes(k)), text),
    ersetze: (i, e, text) => aendere(eintraege.map((x, k) => (k === i ? e : x)), text),
    entferne: (i, text) => aendere(eintraege.filter((_, k) => k !== i), text),
    modus: () => modus, dreheGeist, api, bildUrl,
  };
})();
