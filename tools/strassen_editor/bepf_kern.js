// Bepflanzung & Ausstattung (Werkzeug B), Teil 1: gemeinsamer Zustand, Daten laden/speichern, Verlauf.
// Generator und Ausschluss rechnet Godot (serve.py → greenery_server.gd).
"use strict";
const Bepf = {
  modus: false, katalog: null, grundrisse: null, areas: [], objects: [], genCache: [], undoStack: [], redoStack: [],
  subtool: "set", keys: [], tabAktiv: null, maus: null, leertaste: false, drawing: false,
  drawShape: "polygon", drawPoints: [], draftArea: null, draftObjects: [], draftVeraltet: 0, draftTimer: null,
  preset: "park", rectFrom: null, brushing: false, brushLast: null, brushBatch: [], brushPreview: [],
  ghostRot: Math.random() * 360, ghostScale: 1 + (Math.random() * 0.3 - 0.15),
  $: (id) => document.getElementById(id),
  deepCopy: (x) => JSON.parse(JSON.stringify(x)),
  dist: (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]),
  r2: (p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100],
};
(() => {
  const { $, deepCopy, dist, r2 } = Bepf;
  Bepf.pushUndo = function pushUndo(text = "Bepflanzung geändert") {
    Bepf.undoStack.push({ areas: deepCopy(Bepf.areas), objects: deepCopy(Bepf.objects) });
    if (Bepf.undoStack.length > 50) Bepf.undoStack.shift();
    Verlauf.merke("bepflanzung", text);
  };
  Bepf.pointInPoly = function pointInPoly(p, poly) {
    if (!poly || poly.length < 3) return false;
    let inside = false;
    for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      const xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
      const cond = yi > p[1] != yj > p[1] && p[0] < (xj - xi) * (p[1] - yi) / (yj - yi) + xi;
      if (cond) inside = !inside;
    }
    return inside;
  };
  Bepf.closestOnSeg = function closestOnSeg(p, a, b) {
    const dx = b[0] - a[0], dy = b[1] - a[1];
    const t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy || 1);
    const tt = Math.max(0, Math.min(1, t));
    return [a[0] + dx * tt, a[1] + dy * tt];
  };
  Bepf.areaM2 = function areaM2(poly) {
    if (!poly || poly.length < 3) return 0;
    const o = poly[0];
    let sum = 0;
    for (let i = 0; i < poly.length; i++) {
      const a = [poly[i][0] - o[0], poly[i][1] - o[1]];
      const b = [poly[(i + 1) % poly.length][0] - o[0], poly[(i + 1) % poly.length][1] - o[1]];
      sum += a[0] * b[1] - a[1] * b[0];
    }
    return Math.abs(sum) * 0.5;
  };
  Bepf.defaultArea = function defaultArea(p) {
    const area = { shape: "polygon", points: [], preset: p, density: 1, min_dist: 4, mix: {}, ground: "gras", seed: 1, scale_jitter: 0.15, side_offset: 0 };
    const pr = Bepf.katalog && Bepf.katalog.presets && Bepf.katalog.presets[p] ? Bepf.katalog.presets[p] : null;
    if (pr) {
      area.shape = pr.shape || area.shape;
      area.density = pr.density;
      area.min_dist = pr.min_dist;
      area.mix = deepCopy(pr.mix || {});
      area.ground = pr.ground;
    }
    return area;
  };
  Bepf.ladeDaten = async function ladeDaten() {
    try {
      const r = await fetch("/api/bepflanzung", { cache: "no-store" });
      const j = await r.json();
      const d = j && j.datei ? j.datei : { version: 1, areas: [], objects: [] };
      Bepf.areas = (d.areas || []).map(deepCopy);
      Bepf.objects = (d.objects || []).map(deepCopy);
      Bepf.katalog = j.katalog || null;
    } catch (e) {
      meldung("Bepflanzung laden fehlgeschlagen: " + e, true);
    }
  };
  Bepf.ladeGrundrisse = async function ladeGrundrisse() {
    try {
      const r = await fetch("/api/bepflanzung/grundrisse", { cache: "no-store" });
      Bepf.grundrisse = await r.json();
    } catch (e) {
    }
    zeichnen();
  };
  Bepf.regeneriereGespeichert = async function regeneriereGespeichert() {
    try {
      const r = await fetch("/api/bepflanzung/generieren", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ areas: Bepf.areas }) });
      const j = await r.json();
      Bepf.genCache = (j.areas || []).map((a) => a || []);
    } catch (e) {
      Bepf.genCache = Bepf.areas.map(() => []);
    }
    zeichnen();
  };
  Bepf.speichern = async function speichern(melden = true) {
    try {
      const r = await fetch("/api/bepflanzung", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ version: 1, areas: Bepf.areas, objects: Bepf.objects }) });
      if (!r.ok) throw new Error(await r.text());
      if (melden) meldung("Bepflanzung gespeichert");
    } catch (e) {
      meldung("Bepflanzung konnte nicht gespeichert werden. Läuft der Editor-Server noch?", true);
    }
  };
  Bepf.wiederherstellen = function wiederherstellen(snap) {
    Bepf.areas = (snap.areas || []).map(deepCopy);
    Bepf.objects = (snap.objects || []).map(deepCopy);
    Bepf.draftArea = null;
    Bepf.draftObjects = [];
    const gen = $("bepf-gen");
    if (gen) gen.hidden = true;
    Bepf.regeneriereGespeichert();
    Bepf.speichern(false);
    zeichnen();
  };
  Bepf.tausche = function tausche(von, nach) {
    if (!von.length) return;
    nach.push({ areas: deepCopy(Bepf.areas), objects: deepCopy(Bepf.objects) });
    Bepf.wiederherstellen(von.pop());
  };
  Verlauf.registriere("bepflanzung", {
    leeren() { Bepf.redoStack = []; },
    zurueck() { Bepf.tausche(Bepf.undoStack, Bepf.redoStack); },
    wiederholen() { Bepf.tausche(Bepf.redoStack, Bepf.undoStack); },
  });
  // Cmd+Z bricht zuerst einen angefangenen Entwurf ab.
  Bepf.entwurfAbbrechen = function entwurfAbbrechen() {
    if (!Bepf.modus || !Bepf.drawing) return false;
    Bepf.cancelDrawing();
    return true;
  }
})();
