// Bepflanzung, Teil 3: Entwurf (Generator-Vorschau) und Zeichnen auf der Karte.
"use strict";
(() => {
  const { $, deepCopy, dist, r2 } = Bepf;
  Bepf.scheduleDraft = function scheduleDraft() {
    if (Bepf.draftTimer) clearTimeout(Bepf.draftTimer);
    const id = ++Bepf.draftVeraltet;
    Bepf.draftTimer = setTimeout(async () => {
      if (id !== Bepf.draftVeraltet || !Bepf.draftArea) return;
      try {
        const r = await fetch("/api/bepflanzung/generieren", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ areas: [Bepf.draftArea] }) });
        const j = await r.json();
        if (id !== Bepf.draftVeraltet) return;
        Bepf.draftObjects = j.areas && j.areas[0] ? j.areas[0] : [];
        const c = $("bepf-count");
        if (c) c.textContent = Bepf.draftObjects.length + " Objekte";
        zeichnen();
      } catch (e) {
        meldung("Generieren fehlgeschlagen: " + (e.message || e), true);
      }
    }, 250);
  };
  Bepf.applyDraft = function applyDraft() {
    if (!Bepf.draftArea) return;
    Bepf.pushUndo("Pflanzfläche übernommen");
    Bepf.areas.push(deepCopy(Bepf.draftArea));
    Bepf.draftArea = null;
    Bepf.draftObjects = [];
    const gen = $("bepf-gen");
    if (gen) gen.hidden = true;
    Bepf.regeneriereGespeichert();
    Bepf.speichern();
    zeichnen();
    meldung("Übernommen");
  };
  Bepf.discardDraft = function discardDraft() {
    Bepf.draftArea = null;
    Bepf.draftObjects = [];
    const gen = $("bepf-gen");
    if (gen) gen.hidden = true;
    zeichnen();
  };
  Bepf.weltPunkt = function weltPunkt(ev) {
    const r = karte.canvas.getBoundingClientRect();
    return karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top);
  };
  Bepf.drawObj = function drawObj(o) {
    const key = o.key || "";
    const cat = key.split("/")[0];
    let r = 0.8, farbe = FARBE.NEON_YELLOW;
    if (cat === "baeume") {
      r = 3;
      farbe = FARBE.NEON_GREEN;
    } else if (cat === "buesche") {
      r = 1.2;
      farbe = FARBE.NEON_GREEN;
    } else if (cat === "blumen") {
      r = 0.6;
      farbe = FARBE.NEON_PINK;
    } else if (cat === "gras") {
      r = 0.6;
      farbe = FARBE.GRASS;
    }
    r *= o.scale || 1;
    if (cat === "strasse" || cat === "park" || cat === "plaetze") {
      // Möbel und Deko: Quadrat in Orange/Violett, auch weit herausgezoomt sichtbar.
      const h = Math.max(r, 3 / karte.skala);
      karte.ctx.fillStyle = cat === "strasse" ? FARBE.NEON_ORANGE : FARBE.NEON_VIOLET;
      karte.ctx.fillRect(o.x - h, o.z - h, 2 * h, 2 * h);
      return;
    }
    karte.kreis([o.x, o.z], r, farbe, true, cat === "baeume" ? 3.5 : 2.5);
  };
  Bepf.drawGround = function drawGround(a) {
    if (!a || a.shape !== "polygon") return;
    const g = a.ground;
    let farbe = null, ga = 1;
    if (g === "wiese" || g === "gras") {
      farbe = FARBE.NEON_GREEN;
      ga = 0.12;
    } else if (g === "kies") {
      farbe = FARBE.CURB;
      ga = 0.5;
    }
    if (!farbe) return;
    const pts = a.points;
    if (!pts || pts.length < 3) return;
    if (!S.ebenen.gruen && !Bepf.draftArea && !Bepf.drawing) return;
    const ctx = karte.ctx;
    const base = Bepf.modus ? 1 : 0.45;
    ctx.globalAlpha = base * ga;
    ctx.fillStyle = farbe;
    ctx.beginPath();
    ctx.moveTo(pts[0][0], pts[0][1]);
    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1]);
    ctx.closePath();
    ctx.fill();
    ctx.globalAlpha = base;
  };
  Bepf.zeichneBepflanzung = function zeichneBepflanzung() {
    const vorher = Bepf.modus;
    Bepf.modus = S.werkzeug === "bepflanzung";
    // Gebäude können sich seit dem letzten Mal geändert haben: Grundrisse neu holen.
    if (Bepf.modus && !vorher) Bepf.ladeGrundrisse();
    const panel = $("bepf-panel");
    if (panel) panel.hidden = !Bepf.modus;
    const ctx = karte.ctx;
    const base = Bepf.modus ? 1 : 0.45;
    ctx.save();
    ctx.globalAlpha = base;
    for (const a of Bepf.areas) Bepf.drawGround(a);
    const allObjs = [];
    for (const arr of Bepf.genCache) if (Array.isArray(arr)) allObjs.push(...arr);
    allObjs.push(...Bepf.objects);
    if (Bepf.draftArea) allObjs.push(...Bepf.draftObjects);
    if (Bepf.brushPreview.length) allObjs.push(...Bepf.brushPreview);
    ctx.globalAlpha = Math.max(base, 0.85);
    for (const o of allObjs) Bepf.drawObj(o);
    ctx.globalAlpha = base;
    for (const a of Bepf.areas) {
      const pts = a.points;
      if (a.shape === "line") karte.linie(pts, FARBE.NEON_PINK, 1, 1);
      else karte.polygon(pts, FARBE.NEON_PINK);
    }
    if (Bepf.draftArea) {
      Bepf.drawGround(Bepf.draftArea);
      for (const o of Bepf.draftObjects) Bepf.drawObj(o);
      const pts = Bepf.draftArea.points;
      if (Bepf.draftArea.shape === "line") karte.linie(pts, FARBE.NEON_CYAN, 1, 1);
      else karte.polygon(pts, FARBE.NEON_CYAN);
    }
    if (Bepf.drawing) {
      if (Bepf.drawPoints.length >= 2) {
        if (Bepf.drawShape === "polygon") karte.polygon(Bepf.drawPoints, FARBE.NEON_CYAN);
        else karte.linie(Bepf.drawPoints, FARBE.NEON_CYAN, 0.5, 1);
      }
      if (Bepf.maus && Bepf.drawPoints.length >= 1) karte.linie([Bepf.drawPoints[Bepf.drawPoints.length - 1], Bepf.maus], FARBE.NEON_CYAN, 0.5, 1);
      for (const p of Bepf.drawPoints) karte.kreis(p, 0.5, FARBE.NEON_CYAN, true, 2);
    }
    if (Bepf.rectFrom && Bepf.maus) {
      const corners = [Bepf.rectFrom, [Bepf.maus[0], Bepf.rectFrom[1]], [Bepf.maus[0], Bepf.maus[1]], [Bepf.rectFrom[0], Bepf.maus[1]]];
      karte.polygon(corners, FARBE.NEON_CYAN);
    }
    if (Bepf.modus && Bepf.grundrisse && Array.isArray(Bepf.grundrisse.polys)) {
      for (const poly of Bepf.grundrisse.polys) {
        if (poly && poly.length >= 3) karte.polygon(poly, FARBE.NEON_VIOLET);
      }
    }
    if (Bepf.modus && Bepf.subtool === "set" && Bepf.keys.length && Bepf.maus) {
      const cat = Bepf.keys[0].split("/")[0];
      let r = 0.8;
      if (cat === "baeume") r = 3;
      else if (cat === "buesche") r = 1.2;
      else if (cat === "blumen" || cat === "gras") r = 0.6;
      r *= Bepf.ghostScale;
      const platz = Strassenrand.einrasten(Bepf.maus, Bepf.keys[0]);
      karte.kreis(platz.p, r, platz.ok ? FARBE.NEON_CYAN : FARBE.NEON_PINK, false, 4);
    }
    ctx.globalAlpha = 1;
    ctx.restore();
  };
})();
