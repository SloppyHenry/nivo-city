// Gemeinsame Helfer für Module, die mehrere Straßen-Operationen auf einmal anlegen
// (Raster, Parallel, Mehrfachauswahl, Beheben) und kleine Bedienhilfen.
"use strict";

const Ops = (() => {
  const r2 = (p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100];

  // add-Operation mit Wegeart, Typ, Klasse und Name aus der Leiste oben.
  function neu(punkte) {
    const art = $("art").value;
    const op = { op: "add", kind: art, class: Werkzeuge.klasse().name, name: $("name").value.trim(), points: punkte.map(r2) };
    if (art === "strasse") {
      op.type = $("typ").value;
      if (op.type === "einbahn") op.oneway = "forward";
    }
    if (art === "gleis") delete op.class;
    return op;
  }

  // Mehrere Operationen = ein Schritt im gemeinsamen Verlauf.
  function anhaengen(liste, text) {
    if (!liste.length) return;
    for (const op of liste) S.ops.push(op);
    Verlauf.merke("strassen", text, liste.length);
    Ux.dirty(true);
    seitenleiste();
    zeichnen();
  }

  const loeschOp = (e) => {
    const op = { op: "remove", kind: e.kind || "strasse", class: e.class, points: e.points.map(r2) };
    if (op.kind === "gleis") delete op.class;
    return op;
  };

  const wPunkt = (ev) => {
    const r = karte.canvas.getBoundingClientRect();
    return karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top);
  };
  const imFeld = (ev) => ["INPUT", "SELECT", "TEXTAREA"].includes(ev.target.tagName);

  // Panel in die Seitenleiste legen (versteckt, bis sein Werkzeug aktiv ist).
  function panel(id, titel, werkzeug) {
    const d = document.createElement("details");
    d.id = id; d.hidden = true; d.open = true;
    d.innerHTML = `<summary>${titel}</summary><div class="inhalt"></div>`;
    document.querySelector("aside").prepend(d);
    if (werkzeug) Ux.panelFuer(werkzeug, id);
    return d.querySelector(".inhalt");
  }

  function stil(css) {
    const el = document.createElement("style");
    el.textContent = css;
    document.head.appendChild(el);
  }

  return { r2, neu, anhaengen, loeschOp, wPunkt, imFeld, panel, stil };
})();
