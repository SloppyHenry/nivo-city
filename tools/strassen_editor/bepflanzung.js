// Bepflanzung & Ausstattung im Straßeneditor (Werkzeug B): Katalog, Setzen, Pinsel,
// Flächen-Generator. Generator und Ausschluss rechnet Godot (serve.py → greenery_server.gd).
"use strict";
const Bepflanzung = (() => {
  let modus = false, katalog = null, grundrisse = null, areas = [], objects = [], genCache = [], undoStack = [];
  let subtool = "set", keys = [], tabAktiv = null, maus = null, leertaste = false, drawing = false;
  let drawShape = "polygon", drawPoints = [], draftArea = null, draftObjects = [], draftVeraltet = 0, draftTimer = null;
  let preset = "park", rectFrom = null, brushing = false, brushLast = null, brushBatch = [], brushPreview = [];
  let ghostRot = Math.random() * 360, ghostScale = 1 + (Math.random() * 0.3 - 0.15);
  const $ = (id) => document.getElementById(id);
  const deepCopy = (x) => JSON.parse(JSON.stringify(x));
  const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
  const r2 = (p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100];
  let redoStack = [];
  function pushUndo(text = "Bepflanzung geändert") {
    undoStack.push({ areas: deepCopy(areas), objects: deepCopy(objects) });
    if (undoStack.length > 50) undoStack.shift();
    Verlauf.merke("bepflanzung", text);
  }
  function pointInPoly(p, poly) {
    if (!poly || poly.length < 3) return false;
    let inside = false;
    for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      const xi = poly[i][0], yi = poly[i][1], xj = poly[j][0], yj = poly[j][1];
      const cond = yi > p[1] != yj > p[1] && p[0] < (xj - xi) * (p[1] - yi) / (yj - yi) + xi;
      if (cond) inside = !inside;
    }
    return inside;
  }
  function closestOnSeg(p, a, b) {
    const dx = b[0] - a[0], dy = b[1] - a[1];
    const t = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy || 1);
    const tt = Math.max(0, Math.min(1, t));
    return [a[0] + dx * tt, a[1] + dy * tt];
  }
  function areaM2(poly) {
    if (!poly || poly.length < 3) return 0;
    const o = poly[0];
    let sum = 0;
    for (let i = 0; i < poly.length; i++) {
      const a = [poly[i][0] - o[0], poly[i][1] - o[1]];
      const b = [poly[(i + 1) % poly.length][0] - o[0], poly[(i + 1) % poly.length][1] - o[1]];
      sum += a[0] * b[1] - a[1] * b[0];
    }
    return Math.abs(sum) * 0.5;
  }
  function defaultArea(p) {
    const area = { shape: "polygon", points: [], preset: p, density: 1, min_dist: 4, mix: {}, ground: "gras", seed: 1, scale_jitter: 0.15, side_offset: 0 };
    const pr = katalog && katalog.presets && katalog.presets[p] ? katalog.presets[p] : null;
    if (pr) {
      area.shape = pr.shape || area.shape;
      area.density = pr.density;
      area.min_dist = pr.min_dist;
      area.mix = deepCopy(pr.mix || {});
      area.ground = pr.ground;
    }
    return area;
  }
  async function ladeDaten() {
    try {
      const r = await fetch("/api/bepflanzung", { cache: "no-store" });
      const j = await r.json();
      const d = j && j.datei ? j.datei : { version: 1, areas: [], objects: [] };
      areas = (d.areas || []).map(deepCopy);
      objects = (d.objects || []).map(deepCopy);
      katalog = j.katalog || null;
    } catch (e) {
      meldung("Bepflanzung laden fehlgeschlagen: " + e, true);
    }
  }
  async function ladeGrundrisse() {
    try {
      const r = await fetch("/api/bepflanzung/grundrisse", { cache: "no-store" });
      grundrisse = await r.json();
    } catch (e) {
    }
    zeichnen();
  }
  async function regeneriereGespeichert() {
    try {
      const r = await fetch("/api/bepflanzung/generieren", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ areas }) });
      const j = await r.json();
      genCache = (j.areas || []).map((a) => a || []);
    } catch (e) {
      genCache = areas.map(() => []);
    }
    zeichnen();
  }
  async function speichern(melden = true) {
    try {
      const r = await fetch("/api/bepflanzung", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ version: 1, areas, objects }) });
      if (!r.ok) throw new Error(await r.text());
      if (melden) meldung("Bepflanzung gespeichert");
    } catch (e) {
      meldung("Bepflanzung konnte nicht gespeichert werden. Läuft der Editor-Server noch?", true);
    }
  }
  function bauePanel() {
    const el = $("bepf-inhalt");
    if (!el || el.dataset.built) return;
    el.dataset.built = "1";
    el.innerHTML = `<style>#bepf-inhalt{display:flex;flex-direction:column;gap:8px}.bepf-sub{display:flex;flex-wrap:wrap;gap:4px}.bepf-sub button{padding:4px 8px;font-size:11px}.bepf-sub button.aktiv{border-color:var(--cyan);color:var(--hell);background:rgba(34,231,255,.12)}.bepf-tabs{display:flex;gap:4px;flex-wrap:wrap}.bepf-tabs button{padding:3px 7px;font-size:10px}.bepf-tabs button.aktiv{border-color:var(--pink)}.bepf-grid{display:grid;grid-template-columns:repeat(2,1fr);gap:4px;max-height:200px;overflow:auto}.bepf-item{display:flex;flex-direction:column;align-items:center;gap:2px;padding:4px;border:1px solid var(--curb);border-radius:6px;cursor:pointer;font-size:10px}.bepf-item.sel{border-color:var(--cyan);background:rgba(34,231,255,.1)}.bepf-item img{width:40px;height:40px;object-fit:contain}.bepf-gen{display:flex;flex-direction:column;gap:6px;border-top:1px solid var(--rand);padding-top:8px}.bepf-gen label{display:flex;justify-content:space-between;font-size:10px}.bepf-gen input[type=range]{width:100%}.bepf-gen select,.bepf-gen input[type=number]{width:100%}.bepf-btns{display:flex;flex-wrap:wrap;gap:4px}</style><div class="bepf-sub" id="bepf-sub"></div><div id="bepf-kat"></div><div id="bepf-gen" hidden></div>`;
    const sub = $("bepf-sub");
    for (const [id, lab] of [["set", "Setzen"], ["pinsel", "Pinsel"], ["flaeche", "Fläche"], ["linie", "Linie"], ["rechteck", "Rechteck"], ["loeschen", "Löschen"]]) {
      const b = document.createElement("button");
      b.textContent = lab;
      b.dataset.sub = id;
      b.addEventListener("click", () => {
        subtool = id;
        aktualisiereSubButtons();
        zeichnen();
      });
      sub.appendChild(b);
    }
    aktualisiereSubButtons();
  }
  function aktualisiereSubButtons() {
    document.querySelectorAll("#bepf-sub button").forEach((b) => {
      b.classList.toggle("aktiv", b.dataset.sub === subtool);
    });
  }
  function baueKatalog() {
    const container = $("bepf-kat");
    if (!container) return;
    container.innerHTML = "";
    if (!katalog) {
      container.textContent = "Lade Katalog …";
      return;
    }
    if (!tabAktiv) tabAktiv = Object.keys(katalog.tabs)[0];
    const tabDiv = document.createElement("div");
    tabDiv.className = "bepf-tabs";
    for (const t of Object.keys(katalog.tabs)) {
      const b = document.createElement("button");
      b.textContent = t;
      b.dataset.tab = t;
      if (t === tabAktiv) b.classList.add("aktiv");
      b.addEventListener("click", () => {
        tabAktiv = t;
        baueKatalog();
      });
      tabDiv.appendChild(b);
    }
    container.appendChild(tabDiv);
    const grid = document.createElement("div");
    grid.className = "bepf-grid";
    for (const key of katalog.tabs[tabAktiv] || []) {
      const item = document.createElement("div");
      item.className = "bepf-item";
      if (keys.includes(key)) item.classList.add("sel");
      const img = document.createElement("img");
      const parts = key.split("/");
      img.src = "/api/vorschaubild/" + parts[0] + "__" + parts[1] + ".png";
      img.alt = key;
      const lab = document.createElement("div");
      lab.textContent = katalog.labels && katalog.labels[key] ? katalog.labels[key] : key;
      item.appendChild(img);
      item.appendChild(lab);
      item.addEventListener("click", (ev) => {
        if (ev.shiftKey || ev.metaKey || ev.ctrlKey) {
          const idx = keys.indexOf(key);
          if (idx >= 0) keys.splice(idx, 1);
          else keys.push(key);
        } else keys = [key];
        baueKatalog();
        zeichnen();
      });
      grid.appendChild(item);
    }
    container.appendChild(grid);
  }
  function baueGenerator() {
    const el = $("bepf-gen");
    if (!el) return;
    el.innerHTML = `<div class="bepf-gen"><label>Vorlage</label><select id="bepf-preset"></select><label>Dichte <span id="bepf-dichte-val"></span></label><input type="range" id="bepf-dichte" min="0.1" max="20" step="0.1"><label>Mindestabstand <span id="bepf-mindist-val"></span></label><input type="range" id="bepf-mindist" min="0.5" max="20" step="0.5"><label>Seitenversatz <span id="bepf-side-val"></span></label><input type="range" id="bepf-side" min="0" max="10" step="0.5"><label>Boden</label><select id="bepf-ground"></select><label>Seed</label><input type="number" id="bepf-seed" min="0" max="1000000" step="1"><div class="bepf-btns"><button id="bepf-reroll">Neu würfeln</button><button id="bepf-mix">Auswahl als Mischung</button><button id="bepf-apply">Übernehmen</button><button id="bepf-discard">Verwerfen</button></div><div id="bepf-count">0 Objekte</div></div>`;
    const psel = $("bepf-preset");
    for (const p of ["park", "wald", "wiese", "allee", "hecke"]) {
      const o = document.createElement("option");
      o.value = p;
      o.textContent = Begriffe.gross(p);
      psel.appendChild(o);
    }
    const gsel = $("bepf-ground");
    for (const g of ["wiese", "gras", "kies", "keiner"]) {
      const o = document.createElement("option");
      o.value = g;
      o.textContent = g;
      gsel.appendChild(o);
    }
    psel.addEventListener("change", () => {
      if (!draftArea) return;
      preset = psel.value;
      draftArea.preset = preset;
      const pr = katalog && katalog.presets ? katalog.presets[preset] : null;
      if (pr) {
        draftArea.shape = pr.shape || draftArea.shape;
        draftArea.density = pr.density;
        draftArea.min_dist = pr.min_dist;
        draftArea.mix = deepCopy(pr.mix || {});
        draftArea.ground = pr.ground;
      }
      syncGenInputs();
      scheduleDraft();
    });
    $("bepf-dichte").addEventListener("input", (e) => {
      if (!draftArea) return;
      draftArea.density = parseFloat(e.target.value);
      syncGenLabels();
      scheduleDraft();
    });
    $("bepf-mindist").addEventListener("input", (e) => {
      if (!draftArea) return;
      draftArea.min_dist = parseFloat(e.target.value);
      syncGenLabels();
      scheduleDraft();
    });
    $("bepf-side").addEventListener("input", (e) => {
      if (!draftArea) return;
      draftArea.side_offset = parseFloat(e.target.value);
      syncGenLabels();
      scheduleDraft();
    });
    gsel.addEventListener("change", (e) => {
      if (!draftArea) return;
      draftArea.ground = e.target.value;
      scheduleDraft();
    });
    $("bepf-seed").addEventListener("change", (e) => {
      if (!draftArea) return;
      draftArea.seed = parseInt(e.target.value, 10) || 1;
      scheduleDraft();
    });
    $("bepf-reroll").addEventListener("click", () => {
      if (!draftArea) return;
      draftArea.seed = Math.floor(Math.random() * 1e6) + 1;
      syncGenInputs();
      scheduleDraft();
    });
    $("bepf-mix").addEventListener("click", () => {
      if (!draftArea) return;
      const m = {};
      for (const k of keys) m[k] = 1;
      draftArea.mix = m;
      scheduleDraft();
    });
    $("bepf-apply").addEventListener("click", () => applyDraft());
    $("bepf-discard").addEventListener("click", () => discardDraft());
  }
  function syncGenInputs() {
    if (!draftArea) return;
    const psel = $("bepf-preset");
    if (psel) psel.value = draftArea.preset || "park";
    const d = $("bepf-dichte");
    if (d) d.value = draftArea.density;
    const m = $("bepf-mindist");
    if (m) m.value = draftArea.min_dist;
    const s = $("bepf-side");
    if (s) s.value = draftArea.side_offset || 0;
    const g = $("bepf-ground");
    if (g) g.value = draftArea.ground || "gras";
    const se = $("bepf-seed");
    if (se) se.value = draftArea.seed;
    const side = $("bepf-side");
    if (side) side.disabled = draftArea.shape !== "line";
    syncGenLabels();
  }
  function syncGenLabels() {
    if (!draftArea) return;
    const dv = $("bepf-dichte-val");
    if (dv) dv.textContent = draftArea.density.toFixed(1);
    const mv = $("bepf-mindist-val");
    if (mv) mv.textContent = draftArea.min_dist.toFixed(1);
    const sv = $("bepf-side-val");
    if (sv) sv.textContent = (draftArea.side_offset || 0).toFixed(1);
  }
  function scheduleDraft() {
    if (draftTimer) clearTimeout(draftTimer);
    const id = ++draftVeraltet;
    draftTimer = setTimeout(async () => {
      if (id !== draftVeraltet || !draftArea) return;
      try {
        const r = await fetch("/api/bepflanzung/generieren", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ areas: [draftArea] }) });
        const j = await r.json();
        if (id !== draftVeraltet) return;
        draftObjects = j.areas && j.areas[0] ? j.areas[0] : [];
        const c = $("bepf-count");
        if (c) c.textContent = draftObjects.length + " Objekte";
        zeichnen();
      } catch (e) {
        meldung("Generieren fehlgeschlagen: " + (e.message || e), true);
      }
    }, 250);
  }
  function applyDraft() {
    if (!draftArea) return;
    pushUndo("Pflanzfläche übernommen");
    areas.push(deepCopy(draftArea));
    draftArea = null;
    draftObjects = [];
    const gen = $("bepf-gen");
    if (gen) gen.hidden = true;
    regeneriereGespeichert();
    speichern();
    zeichnen();
    meldung("Übernommen");
  }
  function discardDraft() {
    draftArea = null;
    draftObjects = [];
    const gen = $("bepf-gen");
    if (gen) gen.hidden = true;
    zeichnen();
  }
  function weltPunkt(ev) {
    const r = karte.canvas.getBoundingClientRect();
    return karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top);
  }
  function drawObj(o) {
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
    karte.kreis([o.x, o.z], r, farbe, true, 2);
  }
  function drawGround(a) {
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
    const ctx = karte.ctx;
    const base = modus ? 1 : 0.45;
    ctx.globalAlpha = base * ga;
    ctx.fillStyle = farbe;
    ctx.beginPath();
    ctx.moveTo(pts[0][0], pts[0][1]);
    for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1]);
    ctx.closePath();
    ctx.fill();
    ctx.globalAlpha = base;
  }
  function zeichneBepflanzung() {
    modus = S.werkzeug === "bepflanzung";
    const panel = $("bepf-panel");
    if (panel) panel.hidden = !modus;
    const ctx = karte.ctx;
    const base = modus ? 1 : 0.45;
    ctx.save();
    ctx.globalAlpha = base;
    for (const a of areas) drawGround(a);
    const allObjs = [];
    for (const arr of genCache) if (Array.isArray(arr)) allObjs.push(...arr);
    allObjs.push(...objects);
    if (draftArea) allObjs.push(...draftObjects);
    if (brushPreview.length) allObjs.push(...brushPreview);
    for (const o of allObjs) drawObj(o);
    for (const a of areas) {
      const pts = a.points;
      if (a.shape === "line") karte.linie(pts, FARBE.NEON_PINK, 1, 1);
      else karte.polygon(pts, FARBE.NEON_PINK);
    }
    if (draftArea) {
      drawGround(draftArea);
      for (const o of draftObjects) drawObj(o);
      const pts = draftArea.points;
      if (draftArea.shape === "line") karte.linie(pts, FARBE.NEON_CYAN, 1, 1);
      else karte.polygon(pts, FARBE.NEON_CYAN);
    }
    if (drawing) {
      if (drawPoints.length >= 2) {
        if (drawShape === "polygon") karte.polygon(drawPoints, FARBE.NEON_CYAN);
        else karte.linie(drawPoints, FARBE.NEON_CYAN, 0.5, 1);
      }
      if (maus && drawPoints.length >= 1) karte.linie([drawPoints[drawPoints.length - 1], maus], FARBE.NEON_CYAN, 0.5, 1);
      for (const p of drawPoints) karte.kreis(p, 0.5, FARBE.NEON_CYAN, true, 2);
    }
    if (rectFrom && maus) {
      const corners = [rectFrom, [maus[0], rectFrom[1]], [maus[0], maus[1]], [rectFrom[0], maus[1]]];
      karte.polygon(corners, FARBE.NEON_CYAN);
    }
    if (modus && grundrisse && Array.isArray(grundrisse.polys)) {
      for (const poly of grundrisse.polys) {
        if (poly && poly.length >= 3) karte.polygon(poly, FARBE.NEON_VIOLET);
      }
    }
    if (modus && subtool === "set" && keys.length && maus) {
      const cat = keys[0].split("/")[0];
      let r = 0.8;
      if (cat === "baeume") r = 3;
      else if (cat === "buesche") r = 1.2;
      else if (cat === "blumen" || cat === "gras") r = 0.6;
      r *= ghostScale;
      karte.kreis(maus, r, FARBE.NEON_CYAN, false, 2);
    }
    ctx.globalAlpha = 1;
    ctx.restore();
  }
  async function platzieren() {
    if (!keys.length) {
      meldung("Wähle zuerst rechts eine Pflanze aus.", true);
      return;
    }
    if (!maus) return;
    let frei = true;
    try {
      const r = await fetch("/api/bepflanzung/frei", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ points: [[maus[0], maus[1]]] }) });
      const j = await r.json();
      frei = !!(j.frei && j.frei[0]);
    } catch (e) {
    }
    if (!frei) {
      meldung("Hier nicht: ragt auf die Straße oder in ein Gebäude", true);
      return;
    }
    const key = keys.length > 1 ? keys[Math.floor(Math.random() * keys.length)] : keys[0];
    const obj = { key, x: r2(maus)[0], z: r2(maus)[1], rot: Math.random() * 360, scale: 1 + (Math.random() * 0.3 - 0.15) };
    pushUndo("Pflanze gesetzt");
    objects.push(obj);
    ghostRot = Math.random() * 360;
    ghostScale = 1 + (Math.random() * 0.3 - 0.15);
    await speichern();
    zeichnen();
    meldung((key.split("/")[1] || key) + " gesetzt");
  }
  async function brushAt() {
    if (!brushing || !maus) return;
    if (brushLast && dist(maus, brushLast) < 3) return;
    brushLast = [maus[0], maus[1]];
    const ang = Math.random() * Math.PI * 2;
    const rad = Math.random() * 2;
    const at = [maus[0] + Math.cos(ang) * rad, maus[1] + Math.sin(ang) * rad];
    let frei = true;
    try {
      const r = await fetch("/api/bepflanzung/frei", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ points: [at] }) });
      const j = await r.json();
      frei = !!(j.frei && j.frei[0]);
    } catch (e) {
    }
    if (!brushing) return;
    if (!frei) return;
    const key = keys.length ? keys[Math.floor(Math.random() * keys.length)] : null;
    if (!key) return;
    const obj = { key, x: r2(at)[0], z: r2(at)[1], rot: Math.random() * 360, scale: 1 + (Math.random() * 0.3 - 0.15) };
    brushBatch.push(obj);
    brushPreview = brushBatch.slice();
    zeichnen();
  }
  function finishBrush() {
    brushing = false;
    if (brushBatch.length === 0) {
      brushLast = null;
      brushPreview = [];
      return;
    }
    pushUndo("Pinselstrich");
    for (const o of brushBatch) objects.push(o);
    const n = brushBatch.length;
    brushBatch = [];
    brushLast = null;
    brushPreview = [];
    speichern();
    zeichnen();
    meldung("Pinsel: " + n + " Objekte");
  }
  function startDrawing(shape) {
    drawing = true;
    drawShape = shape;
    drawPoints = [];
  }
  function addDrawPoint() {
    if (!maus) return;
    if (drawPoints.length && dist(drawPoints[drawPoints.length - 1], maus) < 0.1) return;
    drawPoints.push([maus[0], maus[1]]);
    zeichnen();
  }
  function closeShape() {
    const need = drawShape === "polygon" ? 3 : 2;
    if (drawPoints.length < need) {
      cancelDrawing();
      meldung("Zieh die Fläche mit mindestens 3 Klicks auf.", true);
      return;
    }
    const area = defaultArea(preset);
    area.shape = drawShape;
    area.points = drawPoints.map((p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100]);
    area.seed = Math.floor(Math.random() * 1e6) + 1;
    draftArea = area;
    cancelDrawing();
    const gen = $("bepf-gen");
    if (gen) {
      if (!gen.dataset.built) {
        baueGenerator();
        gen.dataset.built = "1";
      }
      gen.hidden = false;
    }
    syncGenInputs();
    scheduleDraft();
    meldung("Entwurf erstellt");
    zeichnen();
  }
  function cancelDrawing() {
    drawing = false;
    drawPoints = [];
    rectFrom = null;
    zeichnen();
  }
  async function loeschenAt(p) {
    let objIdx = -1, objDist = 2;
    for (let i = 0; i < objects.length; i++) {
      const o = objects[i];
      const d = dist([o.x, o.z], p);
      if (d <= objDist) {
        objDist = d;
        objIdx = i;
      }
    }
    if (objIdx >= 0) {
      pushUndo("Pflanze entfernt");
      objects.splice(objIdx, 1);
      await speichern();
      zeichnen();
      meldung("Entfernt");
      return;
    }
    let areaIdx = -1, best = 1e9;
    for (let i = 0; i < areas.length; i++) {
      const a = areas[i];
      const pts = a.points;
      const shape = a.shape;
      let d = 1e9;
      if (shape === "line") {
        for (let j = 0; j < pts.length - 1; j++) {
          const c = closestOnSeg(p, pts[j], pts[j + 1]);
          d = Math.min(d, dist(c, p));
        }
      } else {
        if (pointInPoly(p, pts)) d = 0;
        else {
          for (let j = 0; j < pts.length; j++) {
            const a2 = pts[j], b = pts[(j + 1) % pts.length];
            const c = closestOnSeg(p, a2, b);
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
      const a = areas[areaIdx];
      const shape = a.shape;
      const pts = a.points;
      let ok = false;
      if (shape === "line") ok = best < 3;
      else ok = pointInPoly(p, pts) || best < 1e-3;
      if (ok) {
        pushUndo("Pflanzfläche entfernt");
        areas.splice(areaIdx, 1);
        await regeneriereGespeichert();
        await speichern();
        zeichnen();
        meldung("Entfernt");
        return;
      }
    }
    meldung("Hier ist nichts zum Entfernen.", true);
  }
  function wiederherstellen(snap) {
    areas = (snap.areas || []).map(deepCopy);
    objects = (snap.objects || []).map(deepCopy);
    draftArea = null;
    draftObjects = [];
    const gen = $("bepf-gen");
    if (gen) gen.hidden = true;
    regeneriereGespeichert();
    speichern(false);
    zeichnen();
  }
  function tausche(von, nach) {
    if (!von.length) return;
    nach.push({ areas: deepCopy(areas), objects: deepCopy(objects) });
    wiederherstellen(von.pop());
  }
  Verlauf.registriere("bepflanzung", {
    leeren() { redoStack = []; },
    zurueck() { tausche(undoStack, redoStack); },
    wiederholen() { tausche(redoStack, undoStack); },
  });
  // Cmd+Z bricht zuerst einen angefangenen Entwurf ab.
  function entwurfAbbrechen() {
    if (!modus || !drawing) return false;
    cancelDrawing();
    return true;
  }
  function registriereMaus() {
    const c = karte.canvas;
    c.addEventListener("mousedown", canvasMousedown, true);
    c.addEventListener("dblclick", canvasDblclick, true);
    c.addEventListener("contextmenu", canvasContext, true);
    window.addEventListener("mousemove", windowMove);
    window.addEventListener("mouseup", windowUp);
  }
  function canvasMousedown(ev) {
    if (!modus) return;
    if (ev.button === 1) return;
    const p = weltPunkt(ev);
    maus = p;
    if (ev.button === 2) {
      loeschenAt(p);
      ev.stopImmediatePropagation();
      ev.preventDefault();
      return;
    }
    if (ev.button !== 0) return;
    if (leertaste) return;
    ev.stopImmediatePropagation();
    ev.preventDefault();
    if (subtool === "set") {
      platzieren();
    } else if (subtool === "pinsel") {
      if (!keys.length) {
        meldung("Wähle zuerst rechts eine Pflanze aus.", true);
        return;
      }
      brushing = true;
      brushLast = null;
      brushBatch = [];
      brushPreview = [];
      brushAt();
    } else if (subtool === "flaeche") {
      if (!drawing) startDrawing("polygon");
      addDrawPoint();
    } else if (subtool === "linie") {
      if (!drawing) startDrawing("line");
      addDrawPoint();
    } else if (subtool === "rechteck") {
      rectFrom = [p[0], p[1]];
    } else if (subtool === "loeschen") {
      loeschenAt(p);
    }
    zeichnen();
  }
  function canvasDblclick(ev) {
    if (!modus) return;
    if (drawing) {
      closeShape();
      ev.stopImmediatePropagation();
      ev.preventDefault();
    }
  }
  function canvasContext(ev) {
    if (modus) ev.preventDefault();
  }
  function windowMove(ev) {
    if (!karte) return;
    const r = karte.canvas.getBoundingClientRect();
    const p = karte.zuWelt(ev.clientX - r.left, ev.clientY - r.top);
    maus = p;
    if (typeof S !== "undefined") S.maus = p;
    if (modus) {
      if (brushing) brushAt();
      zeichnen();
    }
  }
  function windowUp(ev) {
    if (!modus) return;
    if (brushing) finishBrush();
    if (rectFrom) {
      const corners = [rectFrom, [maus[0], rectFrom[1]], [maus[0], maus[1]], [rectFrom[0], maus[1]]];
      rectFrom = null;
      if (areaM2(corners) < 4) {
        cancelDrawing();
        meldung("Fläche zu klein – zieh ein größeres Rechteck.", true);
        return;
      }
      drawShape = "polygon";
      drawPoints = corners;
      closeShape();
    }
  }
  async function init() {
    bauePanel();
    await ladeDaten();
    tabAktiv = katalog && katalog.tabs ? Object.keys(katalog.tabs)[0] : null;
    baueKatalog();
    const gen = $("bepf-gen");
    if (gen) {
      if (!gen.dataset.built) {
        baueGenerator();
        gen.dataset.built = "1";
      }
      gen.hidden = true;
    }
    registriereMaus();
    ladeGrundrisse();
    await regeneriereGespeichert();
  }
  try {
    if (typeof Werkzeuge !== "undefined" && Werkzeuge.vorschau) {
      const alt = Werkzeuge.vorschau;
      Werkzeuge.vorschau = function() {
        alt.apply(this, arguments);
        zeichneBepflanzung();
      };
    }
  } catch (e) {
  }
  window.addEventListener("keydown", (ev) => {
    const tag = ev.target && ev.target.tagName;
    const inField = tag === "INPUT" || tag === "SELECT" || tag === "TEXTAREA";
    if (!inField && (ev.key === "b" || ev.key === "B") && !ev.metaKey && !ev.ctrlKey && !ev.altKey) {
      if (typeof Werkzeuge !== "undefined" && Werkzeuge.setzeWerkzeug) Werkzeuge.setzeWerkzeug("bepflanzung");
      ev.preventDefault();
    }
  }, true);
  window.addEventListener("keydown", (ev) => {
    const tag = ev.target && ev.target.tagName;
    const inField = tag === "INPUT" || tag === "SELECT" || tag === "TEXTAREA";
    if (!modus) return;
    if (inField) return;
    if (ev.key === "Enter") {
      if (drawing) {
        closeShape();
        ev.preventDefault();
      }
    } else if (ev.key === "Escape") {
      if (drawing) {
        cancelDrawing();
        ev.preventDefault();
      }
    }
  }, true);
  window.addEventListener("keydown", (ev) => {
    if (ev.key === " ") leertaste = true;
  }, true);
  window.addEventListener("keyup", (ev) => {
    if (ev.key === " ") leertaste = false;
  }, true);
  window.addEventListener("load", () => {
    init();
  });
  return { init, zeichne: zeichneBepflanzung, entwurfAbbrechen, anzahl: () => objects.length + genCache.reduce((a, g) => a + (Array.isArray(g) ? g.length : 0), 0) };
})();
