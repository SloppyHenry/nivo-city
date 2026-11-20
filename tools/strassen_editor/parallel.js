// Straße parallel versetzen: kopiert das gewählte Straßenstück (oder alle der Mehrfachauswahl)
// im gewünschten Abstand nach links oder rechts (bezogen auf die Zeichenrichtung).
"use strict";

const Parallel = (() => {
  let schluessel = "";
  const feld = () => document.getElementById("pa-abstand");
  const abstand = () => Math.max(1, +(feld() && feld().value) || 30);

  const gewaehlt = () => {
    if (Mehrfach.anzahl()) return Mehrfach.kanten();
    const a = S.auswahl;
    return a && a.art === "kante" && S.netz.graph.edges[a.i] ? [S.netz.graph.edges[a.i]] : [];
  };

  // Linie um d Meter versetzt; d > 0 = links der Laufrichtung (Karte: x rechts, z unten). Gehrung begrenzt.
  function versetzt(pts, d) {
    const n = (a, b) => { const l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return [(b[1] - a[1]) / l, -(b[0] - a[0]) / l]; };
    const out = [];
    for (let i = 0; i < pts.length; i++) {
      const n1 = i > 0 ? n(pts[i - 1], pts[i]) : null, n2 = i < pts.length - 1 ? n(pts[i], pts[i + 1]) : null;
      let v = n1 || n2;
      let s = 1;
      if (n1 && n2) {
        const m = [n1[0] + n2[0], n1[1] + n2[1]];
        const l = Math.hypot(m[0], m[1]) || 1;
        v = [m[0] / l, m[1] / l];
        s = Math.min(3, 1 / Math.max(0.01, v[0] * n1[0] + v[1] * n1[1]));
      }
      out.push([pts[i][0] + v[0] * d * s, pts[i][1] + v[1] * d * s]);
    }
    return out;
  }

  function erzeuge(seite) {
    const k = gewaehlt();
    const d = abstand() * seite;
    const typ = (e) => ((S.netz.street_types || []).find((t) => t.classes && t.classes.includes(e.class) && t.id !== "einbahn") || {}).id;
    const liste = k.map((e) => {
      const op = { op: "add", kind: e.kind || "strasse", class: e.class, name: "", points: versetzt(e.points, d).map(Ops.r2) };
      if (op.kind === "strasse") op.type = typ(e);
      return op;
    });
    Ops.anhaengen(liste, `${liste.length} Straße(n) parallel versetzt`);
    meldung(`${liste.length} Straße(n) ${abstand()} m daneben angelegt (ungeprüft)`);
  }

  function zeigen() {
    const wo = document.getElementById("extra-parallel");
    const k = gewaehlt();
    if (!k.length) { wo.innerHTML = ""; return; }
    const alt = feld() ? feld().value : "30";
    // Beschriftung nach Bildschirmrichtung der Seite (Sehne des ersten Stücks).
    const p = k[0].points, d = Kurven.sub(p[p.length - 1], p[0]), l = Math.hypot(d[0], d[1]) || 1;
    const n = [d[1] / l, -d[0] / l];
    const name = (v) => (Math.abs(v[0]) >= Math.abs(v[1]) ? (v[0] > 0 ? "Rechts →" : "← Links") : v[1] > 0 ? "Unten ↓" : "↑ Oben");
    wo.innerHTML = `<div class="zeile"><label class="feld"><span>Parallel versetzen (m)</span><input id="pa-abstand" type="number" min="1" step="1" value="${alt}"></label>
      <button id="pa-links">${name(n)}</button><button id="pa-rechts">${name([-n[0], -n[1]])}</button></div>`;
    wo.querySelector("#pa-links").onclick = () => erzeuge(1);
    wo.querySelector("#pa-rechts").onclick = () => erzeuge(-1);
    wo.querySelector("#pa-abstand").addEventListener("input", zeichnen);
  }

  function vorschau() {
    const a = S.auswahl;
    const k = gewaehlt();
    const neu = JSON.stringify([a && a.art === "kante" ? a.i : null, Mehrfach.anzahl()]);
    if (neu !== schluessel) { schluessel = neu; zeigen(); }
    if (!k.length || S.werkzeug !== "auswahl") return;
    for (const e of k) {
      for (const s of [1, -1]) {
        const p = versetzt(kantenPunkte(e), abstand() * s);
        karte.strasse(p, S.klassen[e.class], 0.35);
        karte.linie(p, FARBE.NEON_CYAN, 0, 1, [4, 4]);
      }
    }
  }

  function init() {
    const extra = document.createElement("div");
    extra.id = "extra-parallel";
    document.querySelector("#auswahl-panel .inhalt").appendChild(extra);
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
  }
  window.addEventListener("load", init);
  return { versetzt };
})();
