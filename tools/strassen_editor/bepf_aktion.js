// Bepflanzung, Teil 4: Setzen, Pinsel, Flächen zeichnen, Löschen.
"use strict";
(() => {
  const { $, deepCopy, dist, r2 } = Bepf;
  Bepf.platzieren = async function platzieren() {
    if (!Bepf.keys.length) {
      meldung("Wähle zuerst rechts eine Pflanze aus.", true);
      return;
    }
    if (!Bepf.maus) return;
    const key = Bepf.keys.length > 1 ? Bepf.keys[Math.floor(Math.random() * Bepf.keys.length)] : Bepf.keys[0];
    const platz = Strassenrand.einrasten(Bepf.maus, key);
    if (!platz.ok) { meldung(platz.grund, true); return; }
    let frei = true;
    try {
      const r = await fetch("/api/bepflanzung/frei", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ points: [platz.p] }) });
      const j = await r.json();
      frei = !!(j.frei && j.frei[0]);
    } catch (e) {
    }
    if (!frei) {
      meldung("Hier nicht: ragt auf die Straße oder in ein Gebäude", true);
      return;
    }
    const rot = platz.rot === null ? Math.random() * 360 : Math.round(platz.rot);
    const obj = { key, x: r2(platz.p)[0], z: r2(platz.p)[1], rot, scale: 1 + (Math.random() * 0.3 - 0.15) };
    Bepf.pushUndo("Pflanze gesetzt");
    Bepf.objects.push(obj);
    Bepf.ghostRot = Math.random() * 360;
    Bepf.ghostScale = 1 + (Math.random() * 0.3 - 0.15);
    await Bepf.speichern();
    zeichnen();
    meldung((key.split("/")[1] || key) + " gesetzt");
  };
  Bepf.brushAt = async function brushAt() {
    if (!Bepf.brushing || !Bepf.maus) return;
    if (Bepf.brushLast && dist(Bepf.maus, Bepf.brushLast) < 3) return;
    Bepf.brushLast = [Bepf.maus[0], Bepf.maus[1]];
    const ang = Math.random() * Math.PI * 2;
    const rad = Math.random() * 2;
    const at = [Bepf.maus[0] + Math.cos(ang) * rad, Bepf.maus[1] + Math.sin(ang) * rad];
    if (Strassenrand.aufFahrbahn(at)) return;
    let frei = true;
    try {
      const r = await fetch("/api/bepflanzung/frei", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ points: [at] }) });
      const j = await r.json();
      frei = !!(j.frei && j.frei[0]);
    } catch (e) {
    }
    if (!Bepf.brushing) return;
    if (!frei) return;
    const key = Bepf.keys.length ? Bepf.keys[Math.floor(Math.random() * Bepf.keys.length)] : null;
    if (!key) return;
    const obj = { key, x: r2(at)[0], z: r2(at)[1], rot: Math.random() * 360, scale: 1 + (Math.random() * 0.3 - 0.15) };
    Bepf.brushBatch.push(obj);
    Bepf.brushPreview = Bepf.brushBatch.slice();
    zeichnen();
  };
  Bepf.finishBrush = function finishBrush() {
    Bepf.brushing = false;
    if (Bepf.brushBatch.length === 0) {
      Bepf.brushLast = null;
      Bepf.brushPreview = [];
      return;
    }
    Bepf.pushUndo("Pinselstrich");
    for (const o of Bepf.brushBatch) Bepf.objects.push(o);
    const n = Bepf.brushBatch.length;
    Bepf.brushBatch = [];
    Bepf.brushLast = null;
    Bepf.brushPreview = [];
    Bepf.speichern();
    zeichnen();
    meldung("Pinsel: " + n + " Objekte");
  };
  Bepf.startDrawing = function startDrawing(shape) {
    Bepf.drawing = true;
    Bepf.drawShape = shape;
    Bepf.drawPoints = [];
  };
  Bepf.addDrawPoint = function addDrawPoint() {
    if (!Bepf.maus) return;
    if (Bepf.drawPoints.length && dist(Bepf.drawPoints[Bepf.drawPoints.length - 1], Bepf.maus) < 0.1) return;
    Bepf.drawPoints.push([Bepf.maus[0], Bepf.maus[1]]);
    zeichnen();
  };
  Bepf.closeShape = function closeShape() {
    const need = Bepf.drawShape === "polygon" ? 3 : 2;
    if (Bepf.drawPoints.length < need) {
      Bepf.cancelDrawing();
      meldung("Zieh die Fläche mit mindestens 3 Klicks auf.", true);
      return;
    }
    const area = Bepf.defaultArea(Bepf.preset);
    area.shape = Bepf.drawShape;
    area.points = Bepf.drawPoints.map((p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100]);
    area.seed = Math.floor(Math.random() * 1e6) + 1;
    Bepf.draftArea = area;
    Bepf.cancelDrawing();
    const gen = $("bepf-gen");
    if (gen) {
      if (!gen.dataset.built) {
        Bepf.baueGenerator();
        gen.dataset.built = "1";
      }
      gen.hidden = false;
    }
    Bepf.syncGenInputs();
    Bepf.scheduleDraft();
    meldung("Entwurf erstellt");
    zeichnen();
  };
  Bepf.cancelDrawing = function cancelDrawing() {
    Bepf.drawing = false;
    Bepf.drawPoints = [];
    Bepf.rectFrom = null;
    zeichnen();
  };
  Bepf.loeschenAt = async function loeschenAt(p) {
    let objIdx = -1, objDist = 2;
    for (let i = 0; i < Bepf.objects.length; i++) {
      const o = Bepf.objects[i];
      const d = dist([o.x, o.z], p);
      if (d <= objDist) {
        objDist = d;
        objIdx = i;
      }
    }
    if (objIdx >= 0) {
      Bepf.pushUndo("Pflanze entfernt");
      Bepf.objects.splice(objIdx, 1);
      await Bepf.speichern();
      zeichnen();
      meldung("Entfernt");
      return;
    }
    let areaIdx = -1, best = 1e9;
    for (let i = 0; i < Bepf.areas.length; i++) {
      const a = Bepf.areas[i];
      const pts = a.points;
      const shape = a.shape;
      let d = 1e9;
      if (shape === "line") {
        for (let j = 0; j < pts.length - 1; j++) {
          const c = Bepf.closestOnSeg(p, pts[j], pts[j + 1]);
          d = Math.min(d, dist(c, p));
        }
      } else {
        if (Bepf.pointInPoly(p, pts)) d = 0;
        else {
          for (let j = 0; j < pts.length; j++) {
            const a2 = pts[j], b = pts[(j + 1) % pts.length];
            const c = Bepf.closestOnSeg(p, a2, b);
            d = Math.min(d, dist(c, p));
          }
        }
      }
      if (d < best) {
        best = d;
        areaIdx = i;
      }
    }
    if (areaIdx >= 0) {
      const a = Bepf.areas[areaIdx];
      const shape = a.shape;
      const pts = a.points;
      let ok = false;
      if (shape === "line") ok = best < 3;
      else ok = Bepf.pointInPoly(p, pts) || best < 1e-3;
      if (ok) {
        Bepf.pushUndo("Pflanzfläche entfernt");
        Bepf.areas.splice(areaIdx, 1);
        await Bepf.regeneriereGespeichert();
        await Bepf.speichern();
        zeichnen();
        meldung("Entfernt");
        return;
      }
    }
    meldung("Hier ist nichts zum Entfernen.", true);
  };
})();
