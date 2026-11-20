// Werkzeuge: Auswählen, Gerade, Knoten verschieben, Kante löschen.
"use strict";

const Werkzeuge = (() => {
  const FANG_PX = 12;
  let pan = null; // {x, y} letzter Mauspunkt beim Verschieben der Ansicht
  let leertaste = false;
  let shift = false; // Winkelraster beim Zeichnen
  const RASTER_GRAD = 45;

  // Shift: Punkt auf ein 45°-Raster ab dem letzten Stützpunkt zwingen; rastet
  // nur an Knoten/Kanten ein, wenn der Fangpunkt (fast) auf dem Strahl liegt.
  function fangLinie(p) {
    const letzter = S.zeichnung[S.zeichnung.length - 1];
    if (!shift || !letzter) return fang(p);
    const d = Kurven.sub(p, letzter);
    const schritt = (RASTER_GRAD * Math.PI) / 180;
    const w = Math.round(Math.atan2(d[1], d[0]) / schritt) * schritt;
    const l = Math.hypot(d[0], d[1]);
    const q = [letzter[0] + Math.cos(w) * l, letzter[1] + Math.sin(w) * l];
    const f = fang(q);
    const quer = Math.abs(Math.sin(w) * (f.p[0] - letzter[0]) - Math.cos(w) * (f.p[1] - letzter[1]));
    return f.art !== "frei" && quer < 0.5 ? f : { p: q, art: "frei", richtungen: [] };
  }

  const wPunkt = (ev) => {
    const r = karte.canvas.getBoundingClientRect();
    return karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top);
  };
  const fangM = () => FANG_PX / karte.skala;
  const r2 = (p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100];

  function trefferKnoten(p) {
    let best = null;
    S.netz.graph.nodes.forEach((n, i) => {
      const d = Kurven.dist(p, n);
      if (d < fangM() && (!best || d < best.d)) best = { art: "knoten", i, d };
    });
    return best;
  }

  function trefferKante(p) {
    let best = null;
    S.netz.graph.edges.forEach((e, i) => {
      const d = Kurven.naechster(p, kantenPunkte(e)).d;
      const grenze = Math.max(S.klassen[e.class].road_width / 2, fangM());
      if (d < grenze && (!best || d < best.d)) best = { art: "kante", i, d };
    });
    return best || trefferWeg(p);
  }

  // Gleise und Parkwege aus dem Plan (nur wenn ihre Ebene sichtbar ist).
  function trefferWeg(p) {
    let best = null;
    const listen = [["tracks", S.ebenen.gleise], ["other_roads", S.ebenen.wege]];
    for (const [liste, an] of listen) {
      if (!an) continue;
      S.netz.plan[liste].forEach((w, i) => {
        if (w.kind === "strasse") return;
        const d = Kurven.naechster(p, w.points).d;
        if (d < fangM() && (!best || d < best.d)) best = { art: "weg", liste, i, d };
      });
    }
    return best;
  }

  // Richtungen der Kantenarme am Knoten i (vom Knoten weg).
  function arme(i) {
    const out = [];
    for (const e of S.netz.graph.edges) {
      const pts = kantenPunkte(e);
      if (e.a === i) out.push(Kurven.sub(pts[1], pts[0]));
      if (e.b === i) out.push(Kurven.sub(pts[pts.length - 2], pts[pts.length - 1]));
    }
    return out;
  }

  // Einrasten: Knoten vor Kante vor frei.
  function fang(p) {
    const k = trefferKnoten(p);
    if (k) {
      const n = S.netz.graph.nodes[k.i];
      return { p: [n[0], n[1]], art: "knoten", richtungen: arme(k.i) };
    }
    const neu = fangNeu(p);
    if (neu && neu.art === "knoten") return neu;
    const e = trefferKante(p);
    if (e) {
      const pts = e.art === "weg" ? S.netz.plan[e.liste][e.i].points : kantenPunkte(S.netz.graph.edges[e.i]);
      const alt = aufLinie(p, pts);
      return neu && neu.d < alt.d ? neu : alt;
    }
    return neu || { p, art: "frei", richtungen: [] };
  }

  function aufLinie(p, pts) {
    const q = Kurven.naechster(p, pts);
    const d = Kurven.sub(pts[q.seg + 1], pts[q.seg]);
    return { p: q.p, art: "kante", richtungen: [d, [-d[0], -d[1]]], d: q.d };
  }

  // Noch ungeprüfte neue Straßen: ihre Enden wie Knoten, ihre Linien wie Kanten.
  function fangNeu(p) {
    let best = null;
    for (const op of offen()) {
      if (op.op !== "add" || op.points.length < 2) continue;
      const pts = op.points, n = pts.length;
      for (const [ende, nachbar] of [[pts[0], pts[1]], [pts[n - 1], pts[n - 2]]]) {
        const d = Kurven.dist(p, ende);
        if (d < fangM() && (!best || best.art !== "knoten" || d < best.d)) {
          best = { p: ende.slice(), art: "knoten", richtungen: [Kurven.sub(nachbar, ende)], d };
        }
      }
      if (best && best.art === "knoten") continue;
      const l = aufLinie(p, pts);
      if (l.d < fangM() && (!best || l.d < best.d)) best = l;
    }
    return best;
  }

  function klasse() { return S.klassen[$("art").value === "gleis" ? "TRACK" : $("klasse").value]; }

  // Aktuelle Zeichnung inklusive Mauspunkt, geglättet, mit Vorschau-Verstößen.
  function entwurf(mitMaus) {
    const stuetz = S.zeichnung.slice();
    const enden = S.enden.slice();
    if (mitMaus && S.maus) { const f = fangLinie(S.maus); stuetz.push(f.p); enden.push(f); }
    // Gerade: keine Rundung, die Stützpunkte sind die Straße.
    const v = Kurven.pruefeEnden(stuetz, [enden[0], enden[enden.length - 1]], S.netz.rules);
    return { punkte: stuetz, stuetz, verstoesse: v };
  }

  // add-Operation mit Wegeart, Typ, Klasse und Name aus der Leiste oben.
  function neueStrasse(punkte) {
    const op = { op: "add", kind: $("art").value, class: klasse().name,
      name: $("name").value.trim(), points: punkte.map(r2) };
    if (op.kind === "strasse") {
      op.type = $("typ").value;
      if (op.type === "einbahn") op.oneway = "forward"; // Fahrtrichtung = Zeichenrichtung
    }
    if (op.kind === "gleis") delete op.class;
    opAnhaengen(op);
  }

  // Kette beenden (Doppelklick, Enter, Esc).
  function linieFertig() {
    S.zeichnung = []; S.enden = [];
    zeichnen();
  }

  // Gerade wie in Cities: Skylines: jeder Klick legt ein gerades Stück an und
  // baut von dort weiter; Andocken an Straße/Kreuzung beendet die Kette.
  function geradeKlick(f) {
    const letzter = S.zeichnung[S.zeichnung.length - 1];
    if (letzter && Kurven.dist(letzter, f.p) >= 1) {
      neueStrasse([letzter, f.p]);
      meldung(`Gerade angelegt (${Math.round(Kurven.dist(letzter, f.p))} m)`);
      if (f.art !== "frei") { linieFertig(); return; }
    } else if (letzter) return;
    S.zeichnung = [f.p]; S.enden = [f];
  }

  function vorschau() {
    if (S.werkzeug === "linie" && (S.zeichnung.length || S.maus)) {
      const ent = entwurf(true);
      if (ent.punkte.length >= 2) karte.strasse(ent.punkte, klasse(), 0.8);
      for (const p of ent.stuetz) karte.kreis(p, 0, FARBE.NEON_CYAN, true, 3);
      if (ent.punkte.length >= 2) {
        const a = ent.punkte[0], b = ent.punkte[1];
        const grad = ((Math.atan2(-(b[1] - a[1]), b[0] - a[0]) * 180) / Math.PI + 360) % 360;
        karte.text(b, `${Kurven.dist(a, b).toFixed(1)} m · ${grad.toFixed(0)}°`, FARBE.NEON_CYAN);
      }
      if (S.zeichnung.length) {
        for (const v of ent.verstoesse) {
          karte.kreis([v.x, v.z], 5, v.warnung ? FARBE.NEON_ORANGE : ROT, false, 6);
          karte.text([v.x, v.z], v.msg, v.warnung ? FARBE.NEON_ORANGE : ROT);
        }
      }
    }
    if (S.werkzeug === "kreisel" && S.kreisel && S.maus) {
      karte.kreis(S.kreisel, Kurven.dist(S.kreisel, S.maus), FARBE.NEON_CYAN, false);
    }
    Ziehen.vorschau();
    if (S.werkzeug === "kurve") Kurve.vorschau();
  }

  function setzeWerkzeug(w) {
    if (S.werkzeug === "linie" && w !== "linie") { S.zeichnung = []; S.enden = []; }
    if (w !== "kurve") Kurve.abbrechen();
    S.werkzeug = w;
    $("radius").closest(".feld").style.display = w === "kurve" ? "" : "none";
    document.querySelectorAll("[data-werkzeug]").forEach((b) =>
      b.classList.toggle("aktiv", b.dataset.werkzeug === w));
    karte.canvas.style.cursor = w === "auswahl" ? "default" : "crosshair";
    Ux.werkzeugGewechselt(w);
    zeichnen();
  }

  function runter(ev) {
    if (!S.netz) return;
    const p = wPunkt(ev);
    if (ev.button !== 0 || leertaste) { pan = { x: ev.clientX, y: ev.clientY }; return; }
    if (S.werkzeug === "linie") {
      shift = ev.shiftKey;
      const f = fangLinie(p);
      geradeKlick(f);
    } else if (S.werkzeug === "verschieben") {
      const k = trefferKnoten(p);
      if (k) Ziehen.start(k.i, ev);
      else pan = { x: ev.clientX, y: ev.clientY };
    } else if (S.werkzeug === "kurve") {
      Kurve.klick(p, ev);
    } else if (S.werkzeug === "kreisel") {
      if (!S.kreisel) S.kreisel = fang(p).p;
      else {
        const r = Kurven.dist(S.kreisel, p);
        if (r > 3) opAnhaengen({ op: "roundabout", class: $("klasse").value, center: r2(S.kreisel), radius: Math.round(r * 10) / 10 });
        S.kreisel = null;
      }
    } else if (S.werkzeug === "loeschen") {
      const k = trefferKante(p);
      if (k) loescheKante(k.i, k.liste);
    } else {
      S.auswahl = trefferKnoten(p) || trefferKante(p);
      if (!S.auswahl) pan = { x: ev.clientX, y: ev.clientY };
      else if (S.auswahl.art === "knoten") Ziehen.start(S.auswahl.i, ev);
      Seite.zeigeTyp();
      Seite.auswahl();
    }
    zeichnen();
  }

  function bewegen(ev) {
    if (!S.netz) return;
    if (pan) {
      karte.schieben(ev.clientX - pan.x, ev.clientY - pan.y);
      pan = { x: ev.clientX, y: ev.clientY };
    }
    S.maus = wPunkt(ev);
    shift = ev.shiftKey;
    if (S.zieh) Ziehen.bewegen(S.maus, ev);
    S.hover = S.werkzeug === "linie" ? null : trefferKnoten(S.maus) || trefferKante(S.maus);
    if (S.werkzeug === "loeschen" && S.hover && S.hover.art === "knoten") S.hover = null;
    $("koord").textContent = `x ${S.maus[0].toFixed(1)}  z ${S.maus[1].toFixed(1)}`;
    zeichnen();
  }

  function hoch(ev) {
    pan = null;
    if (!S.zieh) return;
    Ziehen.bewegen(wPunkt(ev), ev);
    Ziehen.ende(ev);
    zeichnen();
  }

  function loescheKante(i, liste) {
    const e = liste ? S.netz.plan[liste][i] : S.netz.graph.edges[i];
    const op = { op: "remove", kind: e.kind || "strasse", class: e.class, points: e.points.map(r2) };
    if (op.kind === "gleis") delete op.class;
    opAnhaengen(op);
    S.auswahl = null;
    Seite.auswahl();
  }

  function taste(ev) {
    if (ev.target.tagName === "INPUT" || ev.target.tagName === "SELECT") return;
    const k = ev.key.toLowerCase();
    if (k === " ") { leertaste = true; ev.preventDefault(); return; }
    const kuerzel = { v: "auswahl", l: "linie", m: "auswahl", d: "loeschen", k: "kreisel", c: "kurve" };
    if (kuerzel[k] && !ev.metaKey && !ev.ctrlKey) setzeWerkzeug(kuerzel[k]);
    else if (k === "enter" && S.werkzeug === "linie") linieFertig();
    else if (k === "escape") { linieFertig(); Kurve.abbrechen(); S.kreisel = null; S.zeichnung = []; S.enden = []; S.auswahl = null; Seite.auswahl(); }
    else if (k === "z" && (ev.metaKey || ev.ctrlKey)) { ev.preventDefault(); if (ev.shiftKey) wiederholen(); else rueckgaengig(); }
    else if (k === "delete" && S.auswahl && S.auswahl.art === "kante") loescheKante(S.auswahl.i);
    zeichnen();
  }

  function init() {
    $("radius").closest(".feld").style.display = "none";
    Ux.werkzeugGewechselt("auswahl");
    const c = karte.canvas;
    c.addEventListener("mousedown", runter);
    window.addEventListener("mousemove", bewegen);
    window.addEventListener("mouseup", hoch);
    c.addEventListener("dblclick", () => { if (S.werkzeug === "linie") linieFertig(); });
    c.addEventListener("contextmenu", (ev) => ev.preventDefault());
    c.addEventListener("wheel", (ev) => {
      ev.preventDefault();
      const r = c.getBoundingClientRect();
      karte.zoom(Math.exp(-ev.deltaY * 0.0015), ev.clientX - r.left, ev.clientY - r.top);
      zeichnen();
    }, { passive: false });
    window.addEventListener("keydown", taste);
    window.addEventListener("keyup", (ev) => { if (ev.key === " ") leertaste = false; });
    document.querySelectorAll("[data-werkzeug]").forEach((b) =>
      b.addEventListener("click", () => setzeWerkzeug(b.dataset.werkzeug)));
    $("klasse").addEventListener("change", () => { Seite.typGeaendert(); zeichnen(); });
    for (const id of ["art", "typ"]) {
      $(id).addEventListener("change", () => { fuelleKlassen(); Seite.typGeaendert(); zeichnen(); });
    }
    $("radius").addEventListener("input", zeichnen);
  }

  return { init, vorschau, setzeWerkzeug, loescheKante, fang, klasse, neueStrasse };
})();
