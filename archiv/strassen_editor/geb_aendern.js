// Gebäude ändern (Gebäude-Panel, Modus „Ändern“): Gebäude anklicken, mit R oder Alt+Mausrad drehen,
// „Ähnliches“ tauscht gegen Modelle gleicher Größe. Grundrisse rechnet Godot (/api/gebaeude/grundriss).
"use strict";

const GebAendern = (() => {
  let gew = null, ui = null, groessen = null, letzteDrehung = 0;
  const E = () => Gebaeude.eintraege();
  const imModus = () => S.werkzeug === "gebaeude" && Gebaeude.modus() === "aendern";
  const andere = (i) => E().filter((_, k) => k !== i).map((e) => e.poly);
  const d2 = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
  const name = (k) => k.split("/")[1];
  const gueltig = () => gew !== null && gew < E().length;

  function klick(p) {
    gew = null;
    const l = E();
    for (let i = l.length - 1; i >= 0; i--) if (Bepf.pointInPoly(p, l[i].poly)) { gew = i; break; }
    zeigen(); zeichnen();
  }

  async function drehen(d) {
    if (!gueltig()) return;
    const e = E()[gew];
    const rot = (((e.rot + 90 * d) % 360) + 360) % 360;
    const r = await Gebaeude.api("/grundriss", { key: e.key, x: e.x, z: e.z, rot, taken: andere(gew) });
    if (!r.free) { meldung("Hier kein Platz zum Drehen – Straße oder Nachbar im Weg.", true); return; }
    Gebaeude.ersetze(gew, { ...e, rot, poly: r.poly }, "Gebäude gedreht");
    zeigen();
  }

  // Größen (Breite, Tiefe) aller Modelle einmal holen.
  function ladeGroessen() {
    if (!groessen) {
      groessen = (async () => {
        const m = {};
        for (const k of Gebaeude.schluessel()) {
          const r = await Gebaeude.api("/grundriss", { key: k, x: 5000, z: 5000, rot: 0, taken: [] });
          if (r.poly) m[k] = [d2(r.poly[0], r.poly[1]), d2(r.poly[1], r.poly[2])];
        }
        return m;
      })();
    }
    return groessen;
  }

  async function aehnliches() {
    if (!gueltig()) return;
    const wo = ui.querySelector("#ga-liste");
    wo.innerHTML = "<p class='leise'>Suche gleich große Modelle … (beim ersten Mal ein paar Sekunden)</p>";
    const g = await ladeGroessen();
    const e = E()[gew];
    const [w, t] = g[e.key] || [0, 0];
    const gleich = (a, b) => Math.abs(a - b) <= 1;
    const treffer = Object.keys(g).filter((k) => k !== e.key &&
      ((gleich(g[k][0], w) && gleich(g[k][1], t)) || (gleich(g[k][0], t) && gleich(g[k][1], w))));
    wo.innerHTML = treffer.length
      ? `<div class="kacheln">${treffer.map((k) => `<div class="kachel" data-k="${k}" title="${k}"><img src="${Gebaeude.bildUrl(k)}" alt=""><span>${name(k)}</span></div>`).join("")}</div>`
      : "<p class='leise'>Kein gleich großes Modell im Katalog.</p>";
    wo.querySelectorAll(".kachel").forEach((d) => d.addEventListener("click", () => tauschen(d.dataset.k, g)));
  }

  async function tauschen(k, g) {
    if (!gueltig()) return;
    const e = E()[gew];
    const quer = !(Math.abs(g[k][0] - g[e.key][0]) <= 1 && Math.abs(g[k][1] - g[e.key][1]) <= 1);
    const rot = quer ? (e.rot + 90) % 360 : e.rot;
    const r = await Gebaeude.api("/grundriss", { key: k, x: e.x, z: e.z, rot, taken: andere(gew) });
    if (!r.free) { meldung("Das Modell passt hier nicht (Straße oder Nachbar im Weg).", true); return; }
    Gebaeude.ersetze(gew, { key: k, x: e.x, z: e.z, rot, poly: r.poly }, `Gebäude getauscht: ${name(k)}`);
    zeigen();
  }

  function zeigen() {
    if (!ui) return;
    ui.hidden = !imModus() || !gueltig();
    if (ui.hidden) return;
    const e = E()[gew];
    ui.innerHTML = `<p><b>${name(e.key)}</b> · ${Math.round(e.rot)}°<br><small>${e.key}</small></p>
      <div class="zeile"><button id="ga-dreh">⟳ 90° drehen (R)</button><button id="ga-aehnlich">Ähnliches</button><button id="ga-weg">Löschen</button></div>
      <div id="ga-liste"></div>`;
    ui.querySelector("#ga-dreh").onclick = () => drehen(1);
    ui.querySelector("#ga-aehnlich").onclick = aehnliches;
    ui.querySelector("#ga-weg").onclick = () => { Gebaeude.entferne(gew, "Gebäude gelöscht"); gew = null; zeigen(); };
  }

  function vorschau() {
    if (!imModus()) { if (ui && !ui.hidden) ui.hidden = true; return; }
    if (!gueltig()) { gew = null; return; }
    const c = karte.ctx;
    c.save();
    c.beginPath();
    E()[gew].poly.forEach((q, i) => (i ? c.lineTo(q[0], q[1]) : c.moveTo(q[0], q[1])));
    c.closePath();
    c.strokeStyle = FARBE.NEON_YELLOW; c.lineWidth = 3 / karte.skala; c.stroke();
    c.restore();
  }

  function init() {
    ui = document.createElement("div");
    ui.id = "geb-aendern"; ui.className = "inhalt"; ui.hidden = true;
    document.getElementById("geb-panel").appendChild(ui);
    Ops.stil(`#geb-aendern .kacheln { display:grid; grid-template-columns:repeat(3,1fr); gap:6px; max-height:260px; overflow-y:auto; }
      #geb-aendern .kachel { background:rgba(7,4,15,.6); border:1px solid var(--curb); border-radius:8px; padding:4px; cursor:pointer; text-align:center; }
      #geb-aendern .kachel:hover { border-color:var(--cyan); } #geb-aendern .kachel img { width:100%; aspect-ratio:1; object-fit:contain; image-rendering:pixelated; }
      #geb-aendern .kachel span { display:block; font-size:9.5px; line-height:1.2; word-break:break-all; color:var(--hell); }`);
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    document.querySelectorAll("#geb-inhalt").forEach((n) => n.addEventListener("click", () => setTimeout(zeigen, 0)));
    window.addEventListener("wheel", (ev) => {
      if (!ev.altKey || S.werkzeug !== "gebaeude") return;
      ev.preventDefault(); ev.stopImmediatePropagation();
      if (Date.now() - letzteDrehung < 150) return;
      letzteDrehung = Date.now();
      const d = (ev.deltaY || ev.deltaX) > 0 ? 1 : -1;
      if (Gebaeude.modus() === "aendern") drehen(d); else Gebaeude.dreheGeist(d);
    }, { capture: true, passive: false });
    window.addEventListener("keydown", (ev) => { if (ev.key === "Escape" && gew !== null) { gew = null; zeigen(); zeichnen(); } }, true);
  }
  window.addEventListener("load", init);
  return { klick, drehen };
})();
