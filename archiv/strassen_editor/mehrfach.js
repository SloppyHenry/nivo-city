// Mehrfachauswahl im Werkzeug „Auswählen“: Shift+Klick fügt Straßenstücke hinzu, Shift+Ziehen
// zieht ein Auswahlrechteck. Gemeinsam löschen, verschieben, Typ ändern (Panel „Auswahl“).
"use strict";

const Mehrfach = (() => {
  let sel = new Set(); // Indizes von S.netz.graph.edges
  let band = null, leertaste = false;
  const aktiv = () => S.werkzeug === "auswahl";
  const geloescht = () => new Set(offen().filter((o) => o.op === "remove").map((o) => JSON.stringify(o.points)));
  const kanten = () => [...sel].map((i) => S.netz.graph.edges[i]).filter(Boolean);
  const typFuer = (cls) => ((S.netz.street_types || []).find((t) => t.classes && t.classes.includes(cls) && t.id !== "einbahn") || {}).id;
  const addOp = (e, pts, cls) => {
    const op = { op: "add", kind: e.kind || "strasse", class: cls || e.class, name: "", points: pts.map(Ops.r2) };
    if (op.kind === "strasse") op.type = typFuer(op.class);
    if (op.kind === "gleis") delete op.class;
    return op;
  };

  // Liegt ein Stück der Strecke a–b im Rechteck r = [x0, z0, x1, z1]? (Liang–Barsky)
  function streckeImRechteck(a, b, r) {
    let t0 = 0, t1 = 1;
    const d = [b[0] - a[0], b[1] - a[1]];
    const p = [-d[0], d[0], -d[1], d[1]];
    const q = [a[0] - r[0], r[2] - a[0], a[1] - r[1], r[3] - a[1]];
    for (let i = 0; i < 4; i++) {
      if (p[i] === 0) { if (q[i] < 0) return false; continue; }
      const t = q[i] / p[i];
      if (p[i] < 0) { if (t > t1) return false; t0 = Math.max(t0, t); } else { if (t < t0) return false; t1 = Math.min(t1, t); }
    }
    return true;
  }

  // Indizes der (nicht schon gelöschten) Kanten, die das Rechteck r berühren.
  function kantenImRechteck(r) {
    const weg = geloescht(), out = [];
    S.netz.graph.edges.forEach((e, i) => {
      if (weg.has(JSON.stringify(e.points))) return;
      const pts = kantenPunkte(e);
      for (let k = 0; k + 1 < pts.length; k++) if (streckeImRechteck(pts[k], pts[k + 1], r)) { out.push(i); return; }
    });
    return out;
  }
  const imRechteck = (r) => { for (const i of kantenImRechteck(r)) sel.add(i); };

  const umschalten = (i) => { if (sel.has(i)) sel.delete(i); else sel.add(i); };

  function leeren() { sel = new Set(); zeigen(); zeichnen(); }

  function loeschen() {
    const k = kanten();
    Ops.anhaengen(k.map(Ops.loeschOp), `${k.length} Straßenstücke gelöscht`);
    meldung(`${k.length} Straßenstücke gelöscht (ungeprüft)`);
    sel = new Set(); zeigen();
  }

  function verschieben(dx, dz) {
    const k = kanten();
    const liste = [];
    for (const e of k) liste.push(Ops.loeschOp(e), addOp(e, e.points.map((p) => [p[0] + dx, p[1] + dz])));
    Ops.anhaengen(liste, `${k.length} Straßenstücke verschoben`);
    meldung(`${k.length} Straßenstücke um ${dx} / ${dz} m verschoben (ungeprüft)`);
    sel = new Set(); zeigen();
  }

  function typAendern() {
    const cls = $("klasse").value;
    const k = kanten().filter((e) => e.kind === "strasse" || !e.kind);
    const liste = [];
    for (const e of k) {
      const op = addOp(e, e.points, cls);
      if ($("art").value === "strasse") op.type = $("typ").value;
      liste.push(Ops.loeschOp(e), op);
    }
    Ops.anhaengen(liste, `${k.length} Straßenstücke umgestellt`);
    meldung(`${k.length} Straßenstücke auf ${Begriffe.klasse(cls)} umgestellt (ungeprüft)`);
    sel = new Set(); zeigen();
  }

  function zeigen() {
    const wo = document.getElementById("extra-mehr");
    if (!wo) return;
    const n = sel.size;
    if (!n) { wo.innerHTML = ""; return; }
    const m = kanten().reduce((a, e) => a + Kurven.laenge(e.points), 0);
    wo.innerHTML = `<p><b>${n} Straßenstücke</b> gewählt · ${Math.round(m)} m</p>
      <div class="zeile"><button id="me-weg">Alle löschen</button><button id="me-typ" title="Nimmt Straßenart und Breite aus der Leiste oben">Typ/Breite wie oben</button></div>
      <div class="zeile"><label class="feld"><span>Nach rechts m</span><input id="me-dx" type="number" value="0" step="1"></label>
        <label class="feld"><span>Nach unten m</span><input id="me-dz" type="number" value="0" step="1"></label>
        <button id="me-vs">Verschieben</button></div>
      <p class="hilfe"><kbd>Shift</kbd>+Klick fügt hinzu oder nimmt weg · <kbd>Esc</kbd> hebt auf</p>`;
    wo.querySelector("#me-weg").onclick = loeschen;
    wo.querySelector("#me-typ").onclick = typAendern;
    wo.querySelector("#me-vs").onclick = () => verschieben(+wo.querySelector("#me-dx").value || 0, +wo.querySelector("#me-dz").value || 0);
  }

  function runter(ev) {
    if (!aktiv() || ev.button !== 0 || leertaste || !ev.shiftKey || !S.netz) return;
    ev.stopImmediatePropagation(); ev.preventDefault();
    const p = Ops.wPunkt(ev);
    const k = Werkzeuge.trefferKante(p);
    if (k && k.art === "kante") { // Klick auf ein Stück: umschalten
      if (S.auswahl && S.auswahl.art === "kante") sel.add(S.auswahl.i);
      S.auswahl = null; Seite.auswahl();
      umschalten(k.i); zeigen(); zeichnen();
      band = { a: p, b: p, klick: true };
    } else band = { a: p, b: p, klick: false };
  }
  function bewegen(ev) {
    if (!band) return;
    band.b = Ops.wPunkt(ev);
    if (Kurven.dist(band.a, band.b) * karte.skala > 6) band.klick = false;
    zeichnen();
  }
  function hoch() {
    if (!band) return;
    const b = band; band = null;
    if (!b.klick && Kurven.dist(b.a, b.b) * karte.skala > 6) {
      imRechteck([Math.min(b.a[0], b.b[0]), Math.min(b.a[1], b.b[1]), Math.max(b.a[0], b.b[0]), Math.max(b.a[1], b.b[1])]);
      S.auswahl = null; Seite.auswahl(); zeigen();
    }
    zeichnen();
  }

  function vorschau() {
    if (!aktiv()) return;
    for (const e of kanten()) {
      const k = S.klassen[e.class];
      karte.linie(kantenPunkte(e), FARBE.NEON_YELLOW, k.road_width + 2 * k.sidewalk + 3);
      karte.strasse(kantenPunkte(e), k);
    }
    if (band && !band.klick) {
      const [a, b] = [band.a, band.b];
      karte.rechteck([Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[0], b[0]), Math.max(a[1], b[1])], FARBE.NEON_YELLOW, false);
    }
  }

  function init() {
    const extra = document.createElement("div");
    extra.id = "extra-mehr";
    document.querySelector("#auswahl-panel .inhalt").appendChild(extra);
    Hilfe.hinweis("auswahl", "<kbd>Klick</kbd> wählt aus · Kreuzung ziehen verschiebt sie (<kbd>Alt</kbd> = ohne Magnet) · <kbd>Shift</kbd>+Klick/Ziehen wählt mehrere · <kbd>Entf</kbd> löscht");
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    karte.canvas.addEventListener("mousedown", runter, true);
    window.addEventListener("mousemove", bewegen);
    window.addEventListener("mouseup", hoch);
    window.addEventListener("keydown", (ev) => {
      if (ev.key === " ") leertaste = true;
      if (Ops.imFeld(ev) || !sel.size) return;
      if (ev.key === "Delete" || ev.key === "Backspace") { loeschen(); ev.stopImmediatePropagation(); ev.preventDefault(); }
      else if (ev.key === "Escape") leeren();
    }, true);
    window.addEventListener("keyup", (ev) => { if (ev.key === " ") leertaste = false; });
  }
  window.addEventListener("load", init);
  return { kanten, leeren, anzahl: () => sel.size, kantenImRechteck, geloescht };
})();
