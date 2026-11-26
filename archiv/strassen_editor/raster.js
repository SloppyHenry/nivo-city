// Werkzeug „Raster“ (N): Rechteck aufziehen, Blockgröße wählen -> Straßenraster als add-Operationen.
// Jedes Stück läuft von Kreuzung zu Kreuzung, damit alle Enden genau zusammenfallen.
"use strict";

const Raster = (() => {
  let rechteck = null; // [start, maus]
  let leertaste = false;
  let ui = null;
  const aktiv = () => S.werkzeug === "raster";
  const wert = (id, min) => Math.max(min, +ui.querySelector("#" + id).value || min);

  // Gitter aus Rechteck und Blockgröße: Anzahl Blöcke je Richtung (mind. 1), Endpunkt rastet auf ganze Blöcke.
  function gitter(a, b) {
    const bx = wert("ras-bx", 10), bz = wert("ras-bz", 10);
    const nx = Math.max(1, Math.round(Math.abs(b[0] - a[0]) / bx));
    const nz = Math.max(1, Math.round(Math.abs(b[1] - a[1]) / bz));
    const sx = b[0] >= a[0] ? 1 : -1, sz = b[1] >= a[1] ? 1 : -1;
    return { a, nx, nz, bx: bx * sx, bz: bz * sz };
  }

  // Alle Straßenstücke (je zwei Punkte) des Gitters.
  function stuecke(g) {
    const rand = ui.querySelector("#ras-rand").checked;
    const out = [];
    const pt = (i, j) => [g.a[0] + i * g.bx, g.a[1] + j * g.bz];
    for (let j = 0; j <= g.nz; j++) {
      if (!rand && (j === 0 || j === g.nz)) continue;
      for (let i = 0; i < g.nx; i++) out.push([pt(i, j), pt(i + 1, j)]);
    }
    for (let i = 0; i <= g.nx; i++) {
      if (!rand && (i === 0 || i === g.nx)) continue;
      for (let j = 0; j < g.nz; j++) out.push([pt(i, j), pt(i, j + 1)]);
    }
    return out;
  }

  function bauen() {
    const [a, b] = rechteck;
    rechteck = null;
    if (Math.abs(b[0] - a[0]) < 5 || Math.abs(b[1] - a[1]) < 5) { meldung("Rechteck zu klein – zieh es größer auf.", true); return; }
    const g = gitter(a, b);
    const liste = stuecke(g).map((p) => Ops.neu(p));
    Ops.anhaengen(liste, `Raster ${g.nx}×${g.nz} Blöcke angelegt`);
    meldung(`Raster angelegt: ${g.nx} × ${g.nz} Blöcke, ${liste.length} Straßenstücke (ungeprüft)`);
  }

  function runter(ev) {
    if (!aktiv() || ev.button !== 0 || leertaste || !S.netz) return;
    ev.stopImmediatePropagation(); ev.preventDefault();
    const p = Werkzeuge.fang(Ops.wPunkt(ev)).p;
    rechteck = [p, p];
  }
  function bewegen(ev) {
    if (!aktiv() || !rechteck) return;
    rechteck[1] = Ops.wPunkt(ev);
    zeichnen();
  }
  function hoch() {
    if (rechteck) bauen();
    zeichnen();
  }

  function vorschau() {
    if (!aktiv() || !rechteck) return;
    const [a, b] = rechteck;
    if (Math.abs(b[0] - a[0]) < 5 && Math.abs(b[1] - a[1]) < 5) return;
    const g = gitter(a, b);
    const klasse = Werkzeuge.klasse();
    for (const s of stuecke(g)) karte.strasse(s, klasse, 0.6);
    const e = [a[0] + g.nx * g.bx, a[1] + g.nz * g.bz];
    karte.rechteck([Math.min(a[0], e[0]), Math.min(a[1], e[1]), Math.max(a[0], e[0]), Math.max(a[1], e[1])], FARBE.NEON_YELLOW, false);
    karte.text(e, `${g.nx} × ${g.nz} Blöcke · ${Math.abs(g.nx * g.bx).toFixed(0)} × ${Math.abs(g.nz * g.bz).toFixed(0)} m`, FARBE.NEON_YELLOW);
  }

  function baueUi() {
    ui = Ops.panel("raster-panel", "Raster", "raster");
    ui.innerHTML = `
      <div class="zeile"><label class="feld"><span>Block breit (m)</span><input id="ras-bx" type="number" min="10" step="5" value="60"></label>
        <label class="feld"><span>Block tief (m)</span><input id="ras-bz" type="number" min="10" step="5" value="60"></label></div>
      <div class="schnell"><span>Schnell:</span><button data-b="44">44</button><button data-b="60">60</button><button data-b="80">80</button><button data-b="120">120</button></div>
      <label class="zeile"><input type="checkbox" id="ras-rand" checked> Außenrand mitbauen</label>
      <p class="hilfe">Zieh ein Rechteck auf. Straßenart und Breite stehen oben in der Leiste.
        Der Rand rastet auf ganze Blöcke ein. Rückgängig nimmt das ganze Raster zurück.</p>`;
    ui.querySelectorAll(".schnell button").forEach((b) => b.addEventListener("click", () => {
      ui.querySelector("#ras-bx").value = ui.querySelector("#ras-bz").value = b.dataset.b;
      zeichnen();
    }));
    ui.addEventListener("input", zeichnen);
  }

  function init() {
    Ops.stil(`.zeile { display:flex; gap:8px; margin-bottom:6px; align-items:center; } .zeile .feld { flex:1; }
      .zeile input[type=number] { width:100%; } .schnell { display:flex; gap:4px; align-items:center; margin-bottom:8px; }
      .schnell button { padding:2px 8px; font-size:11px; }`);
    baueUi();
    Hilfe.hinweis("raster", "<kbd>Rechteck ziehen</kbd> legt ein Straßenraster an · Blockgröße rechts · <kbd>Esc</kbd> bricht ab");
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    karte.canvas.addEventListener("mousedown", runter, true);
    window.addEventListener("mousemove", bewegen);
    window.addEventListener("mouseup", hoch);
    window.addEventListener("keydown", (ev) => {
      if (ev.key === " ") leertaste = true;
      if (Ops.imFeld(ev) || ev.metaKey || ev.ctrlKey || ev.altKey) return;
      if (ev.key.toLowerCase() === "n") { Werkzeuge.setzeWerkzeug("raster"); ev.preventDefault(); }
      else if (ev.key === "Escape" && rechteck) { rechteck = null; zeichnen(); }
    }, true);
    window.addEventListener("keyup", (ev) => { if (ev.key === " ") leertaste = false; });
  }
  window.addEventListener("load", init);
  return { gitter, stuecke };
})();
