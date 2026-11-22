"use strict";
// Bau-Modus Mockup: Werkzeuge, Eingabe, Dock, Bildschleife, Startstadt.

const $ = (id) => document.getElementById(id);
const S = {
  tool: "road", roadMode: "straight", roadType: "stadt", autoGrow: true, gridStep: 64,
  zone: 1, brush: 40, bld: CAT[0], rot: 0, tree: 0, terra: "raise", strength: 6,
  A: null, C: null, tan: null, gridFrom: null, flatH: 0,
  ghost: null, guides: [], snap: null, hover: null, mouse: { sx: 0, sy: 0, x: 0, y: 0 },
  down: false, pan: null, keys: new Set(), car: null, follow: false, brushAcc: 0, bulldozed: false,
};
const TOOLS = [
  { id: "road", n: "Straßen", k: "R", col: C.cyan },
  { id: "zone", n: "Viertel", k: "Z", col: C.ny },
  { id: "bld", n: "Gebäude", k: "G", col: C.pink },
  { id: "green", n: "Grün", k: "P", col: C.green },
  { id: "terrain", n: "Gelände", k: "T", col: C.orange },
  { id: "bulldoze", n: "Abriss", k: "B", col: C.red },
];

// --- Einrasten ------------------------------------------------------------------
function snapAt(x, y, tol) {
  let best = null, bd = tol;
  for (const n of nodes.values()) { const d = Math.hypot(n.x - x, n.y - y); if (d < bd) { bd = d; best = { x: n.x, y: n.y, node: n.id, kind: "node" }; } }
  if (best) return best;
  for (const s of segs.values()) {
    if (x < s.bb.x0 - tol || x > s.bb.x1 + tol || y < s.bb.y0 - tol || y > s.bb.y1 + tol) continue;
    const near = nearestOnPoly(s.poly, x, y), lim = Math.max(tol, TYPES[s.type].w / 2);
    if (near.d >= lim || (best && near.d >= best.dd)) continue;
    if (near.s < 6) best = { x: nodes.get(s.a).x, y: nodes.get(s.a).y, node: s.a, kind: "node", dd: near.d };
    else if (s.len - near.s < 6) best = { x: nodes.get(s.b).x, y: nodes.get(s.b).y, node: s.b, kind: "node", dd: near.d };
    else best = { x: near.x, y: near.y, seg: s.id, t: near.t, kind: "seg", dd: near.d };
  }
  return best;
}
function startDirs(A) {
  if (A.node) return nodeDirs(A.node);
  if (A.seg && segs.get(A.seg)) { const s = segs.get(A.seg), p = pointAtS(s.poly, nearestOnPoly(s.poly, A.x, A.y).s); const a = Math.atan2(p.dy, p.dx); return [a, a + Math.PI]; }
  return [];
}
// Freies Ende: 15°-Winkel, Richtung der Anschlussstraße, Hilfslinien, 8-m-Längen.
function freeEnd(A, x, y, shift) {
  S.guides = [];
  const dx = x - A.x, dy = y - A.y, L = Math.hypot(dx, dy);
  if (L < 1) return { x, y };
  let ang = Math.atan2(dy, dx), snapped = false;
  const cands = [];
  for (let k = 0; k < 24; k++) cands.push(k * Math.PI / 12);
  for (const d of startDirs(A)) cands.push(d, d + Math.PI / 2, d - Math.PI / 2);
  let bd = shift ? Infinity : (2.5 * Math.PI) / 180;
  for (const c of cands) { const d = Math.abs(Math.atan2(Math.sin(ang - c), Math.cos(ang - c))); if (d < bd) { bd = d; ang = c; snapped = true; } }
  const ux = Math.cos(ang), uy = Math.sin(ang), tol = 10 / view.z;
  let len = L;
  // Hilfslinien: Verlängerungen gerader Straßen in der Nähe
  for (const s of segs.values()) {
    if (s.c || Math.abs(s.bb.x0 - x) > 500 && Math.abs(s.bb.x1 - x) > 500) continue;
    const a = nodes.get(s.a), b = nodes.get(s.b), vx = b.x - a.x, vy = b.y - a.y, vl = Math.hypot(vx, vy);
    const gx = vx / vl, gy = vy / vl, off = (x - a.x) * -gy + (y - a.y) * gx;
    if (Math.abs(off) > tol) continue;
    const proj = (x - a.x) * gx + (y - a.y) * gy;
    if (proj > -2 && proj < vl + 2) continue;
    if (snapped) { // Schnitt Winkel-Strahl × Hilfslinie
      const den = ux * gy - uy * gx;
      if (Math.abs(den) > 0.05) {
        const tr = ((a.x - A.x) * gy - (a.y - A.y) * gx) / den;
        if (tr > 4 && Math.abs(tr - L) < tol * 3) { len = tr; S.guides.push({ x: a.x, y: a.y, ang: Math.atan2(gy, gx) }); break; }
      }
    } else { x = a.x + gx * proj; y = a.y + gy * proj; S.guides.push({ x: a.x, y: a.y, ang: Math.atan2(gy, gx) }); return { x, y }; }
  }
  if (snapped) S.guides.push({ x: A.x, y: A.y, ang });
  if (snapped && S.guides.length === 1) { const r = Math.round(len / 8) * 8; if (Math.abs(r - len) < 2.5 && r > 0) len = r; }
  return { x: A.x + ux * len, y: A.y + uy * len };
}

// --- Straßen-Vorschau -----------------------------------------------------------
function heightOf(e) { return e.node && nodes.get(e.node) ? nodes.get(e.node).h : Math.max(0.5, hAt(e.x, e.y)); }
function roadGhost(shift) {
  const m = S.mouse;
  S.ghost = null; S.guides = [];
  if (S.roadMode === "upgrade") {
    const s = roadNear(m.x, m.y, 0);
    if (s) S.ghost = { kind: "upgrade", seg: s, poly: s.poly, len: s.len, type: S.roadType, vic: victims(s.poly, S.roadType) };
    return;
  }
  if (S.roadMode === "grid") { if (S.gridFrom) S.ghost = gridGhost(); S.snap = null; return; }
  const sn = snapAt(m.x, m.y, 14 / view.z);
  S.snap = sn;
  if (!S.A) return;
  let B = sn || freeEnd(S.A, m.x, m.y, shift), Cc = null;
  if (S.roadMode === "curve") {
    if (!S.C) { // Richtung wählen
      let c;
      if (S.tan) { const d = Math.max(5, (m.x - S.A.x) * S.tan.x + (m.y - S.A.y) * S.tan.y); c = { x: S.A.x + S.tan.x * d, y: S.A.y + S.tan.y * d }; }
      else c = freeEnd(S.A, m.x, m.y, shift);
      S.ghost = { kind: "dir", c };
      return;
    }
    Cc = S.C;
    if (!sn) B = { x: m.x, y: m.y };
  }
  const poly = samplePoly(S.A, Cc, B), len = poly[poly.length - 1].s, T = TYPES[S.roadType];
  const R = minRadius(S.A, Cc, B), hA = heightOf(S.A), hB = heightOf(B);
  let bad = null;
  if (len < 6) bad = "Zu kurz";
  else if (R < T.minR) bad = `Kurve zu eng: R ${Math.round(R)} m < ${T.minR} m`;
  else if (S.A.node && S.A.node === B.node) bad = "Gleicher Punkt";
  let cross = 0, water = 0;
  const bb = bboxOf(poly, 1);
  for (const s of segs.values()) if (bbHit(bb, s.bb)) cross += polyHits(poly, s.poly).filter((h) => Math.hypot(h.x - S.A.x, h.y - S.A.y) > 4 && Math.hypot(h.x - B.x, h.y - B.y) > 4).length;
  for (let d = 0; d < len; d += 4) { const p = pointAtS(poly, d); if (hAt(p.x, p.y) < 0) water += 4; }
  S.ghost = { kind: "road", A: S.A, B, C: Cc, poly, len, type: S.roadType, R, grade: Math.abs(hB - hA) / len * 100, bad, cross, water, vic: victims(poly, S.roadType) };
}
function gridGhost() {
  const a = S.gridFrom, b = S.mouse, st = S.gridStep;
  const x0 = Math.min(a.x, b.x), x1 = Math.max(a.x, b.x), y0 = Math.min(a.y, b.y), y1 = Math.max(a.y, b.y);
  const lines = [];
  if (x1 - x0 < 16 || y1 - y0 < 16) return { kind: "grid", lines, vic: { blds: [], trees: [] } };
  const nx = Math.max(1, Math.round((x1 - x0) / st)), ny = Math.max(1, Math.round((y1 - y0) / st));
  for (let i = 0; i <= nx; i++) { const x = x0 + (i * (x1 - x0)) / nx; lines.push([{ x, y: y0 }, { x, y: y1 }]); }
  for (let j = 0; j <= ny; j++) { const y = y0 + (j * (y1 - y0)) / ny; lines.push([{ x: x0, y }, { x: x1, y }]); }
  const vb = new Set(), vt = new Set();
  const items = lines.map(([p, q]) => { const poly = samplePoly(p, null, q); const v = victims(poly, S.roadType); v.blds.forEach((o) => vb.add(o)); v.trees.forEach((o) => vt.add(o)); return { poly, len: poly[1].s, type: S.roadType }; });
  return { kind: "grid", lines, items, vic: { blds: [...vb], trees: [...vt] }, nx, ny, w: x1 - x0, h: y1 - y0 };
}
function clearVictims(v) {
  for (const b of v.blds) poof(b.x, b.y, C.red);
  const sb = new Set(v.blds), st = new Set(v.trees);
  blds = blds.filter((b) => !sb.has(b)); trees = trees.filter((t) => !st.has(t));
}
function afterRoads(list) {
  for (const s of list) if (segs.has(s.id)) conformTerrain(s);
  if (!S.autoGrow) return;
  let delay = 120;
  for (const s of list) if (segs.has(s.id)) { fillSeg(s, delay); delay += 60; }
}
function nodeAt(p) { for (const n of nodes.values()) if (Math.hypot(n.x - p.x, n.y - p.y) < 0.6) return n.id; return null; }
function roadClick() {
  const m = S.mouse, g = S.ghost;
  if (S.roadMode === "upgrade") {
    if (!g || g.seg.type === S.roadType) return;
    commit(); clearVictims(g.vic); g.seg.type = S.roadType; buildPoly(g.seg); afterRoads([g.seg]);
    toast(`Umgebaut zu ${TYPES[S.roadType].name}`); return;
  }
  if (S.roadMode === "grid") return;
  if (!S.A) { const sn = S.snap || { x: m.x, y: m.y }; S.A = { ...sn }; S.C = null; S.tan = null; return; }
  if (S.roadMode === "curve" && !S.C) { if (g && g.kind === "dir") S.C = g.c; return; }
  if (!g || g.kind !== "road") return;
  if (g.bad) { toast(g.bad, true); return; }
  commit();
  clearVictims(g.vic);
  const before = new Set(segs.keys());
  placeRoad(g.type, g.A, g.B, g.C);
  const fresh = [...segs.values()].filter((s) => !before.has(s.id) && s.type === g.type &&
    nearestOnPoly(g.poly, ...Object.values(pointAtS(s.poly, s.len / 2)).slice(0, 2)).d < 1.5);
  afterRoads(fresh);
  const nb = nodeAt(g.B);
  if (S.roadMode === "curve") { const L = Math.hypot(g.B.x - g.C.x, g.B.y - g.C.y) || 1; S.tan = { x: (g.B.x - g.C.x) / L, y: (g.B.y - g.C.y) / L }; }
  S.A = nb ? { x: nodes.get(nb).x, y: nodes.get(nb).y, node: nb } : null; S.C = null;
}
function gridRelease() {
  const g = S.ghost; S.gridFrom = null; S.ghost = null;
  if (!g || !g.items || !g.items.length) return;
  commit(); clearVictims(g.vic);
  const before = new Set(segs.keys()), tol = 3;
  for (const [p, q] of g.lines) placeRoad(S.roadType, snapAt(p.x, p.y, tol) || p, snapAt(q.x, q.y, tol) || q, null);
  afterRoads([...segs.values()].filter((s) => !before.has(s.id)));
  toast(`Raster ${g.nx}×${g.ny} Blöcke gebaut`);
}
function cancelRoad() { S.A = null; S.C = null; S.tan = null; S.ghost = null; S.gridFrom = null; S.guides = []; }

// --- Ziel unter der Maus (Abriss, Info) -----------------------------------------
function pick(x, y) {
  const k = K();
  let best = null;
  for (const b of blds) {
    if (Math.abs(b.x - x) > 60 || b.y - y < -80 || b.y - y > 140) continue;
    for (let f = 0; f <= 1.001; f += 0.2) if (inOBB(b, x, y + b.h * k * f)) { if (!best || b.y > best.o.y) best = { kind: "bld", o: b }; break; }
  }
  if (best) return best;
  for (const t of trees) if (Math.hypot(t.x - x, t.y - t.h * K() * 0.7 - y) < t.r) return { kind: "tree", o: t };
  const s = roadNear(x, y, 0);
  return s ? { kind: "road", o: s } : null;
}
function bulldoze() {
  const h = S.hover;
  if (!h) return;
  if (!S.bulldozed) { commit(); S.bulldozed = true; }
  if (h.kind === "bld") { blds = blds.filter((b) => b !== h.o); poof(h.o.x, h.o.y, C.red); }
  else if (h.kind === "tree") trees = trees.filter((t) => t !== h.o);
  else if (h.kind === "road") { const p = pointAtS(h.o.poly, h.o.len / 2); removeRoad(h.o.id); poof(p.x, p.y, C.red); }
  S.hover = null;
}

// --- Gebäude setzen ---------------------------------------------------------------
function bldGhost(alt) {
  const m = S.mouse, md = S.bld;
  let b = null;
  if (!alt) {
    let best = null;
    for (const s of segs.values()) {
      if (!TYPES[s.type].sw || m.x < s.bb.x0 - 60 || m.x > s.bb.x1 + 60 || m.y < s.bb.y0 - 60 || m.y > s.bb.y1 + 60) continue;
      const n = nearestOnPoly(s.poly, m.x, m.y);
      if (n.d < 60 && (!best || n.d < best.n.d)) best = { s, n };
    }
    if (best) {
      const p = pointAtS(best.s.poly, best.n.s), T = TYPES[best.s.type];
      const side = Math.sign((m.x - p.x) * -p.dy + (m.y - p.y) * p.dx) || 1;
      const ext = Math.abs(Math.sin(S.rot)) * md.w / 2 + Math.abs(Math.cos(S.rot)) * md.d / 2;
      const off = T.w / 2 + T.sw + 0.8 + ext;
      b = makeBld(md, p.x - p.dy * side * off, p.y + p.dx * side * off, Math.atan2(p.dy, p.dx) + S.rot, side, 4242, 0);
    }
  }
  if (!b) b = makeBld(md, m.x, m.y, S.rot, 1, 4242, 0);
  b.born = 0; b.h = md.h;
  S.ghost = { kind: "bld", b, ok: fits(b) };
}

// --- Pinsel: Viertel, Grün, Gelände -----------------------------------------------
let zoneTouched = null;
function paintZone() {
  const m = S.mouse, r = S.brush;
  zoneTouched = zoneTouched || { x0: Infinity, y0: Infinity, x1: -Infinity, y1: -Infinity, cells: new Set() };
  for (let j = Math.floor((m.y - r) / ZCELL); j <= Math.floor((m.y + r) / ZCELL); j++)
    for (let i = Math.floor((m.x - r) / ZCELL); i <= Math.floor((m.x + r) / ZCELL); i++) {
      if (i < 0 || j < 0 || i >= ZN || j >= ZN) continue;
      if (Math.hypot((i + 0.5) * ZCELL - m.x, (j + 0.5) * ZCELL - m.y) > r) continue;
      if (Z[j * ZN + i] !== S.zone) { Z[j * ZN + i] = S.zone; zoneTouched.cells.add(j * ZN + i); }
    }
  const t = zoneTouched; t.x0 = Math.min(t.x0, m.x - r); t.y0 = Math.min(t.y0, m.y - r); t.x1 = Math.max(t.x1, m.x + r); t.y1 = Math.max(t.y1, m.y + r);
}
function zoneRelease() {
  const t = zoneTouched; zoneTouched = null;
  if (!t || !t.cells.size) return;
  const cellOf = (b) => Math.floor(b.y / ZCELL) * ZN + Math.floor(b.x / ZCELL);
  const gone = blds.filter((b) => t.cells.has(cellOf(b)) && b.m.z !== S.zone);
  gone.forEach((b) => poof(b.x, b.y, C.violet));
  const g = new Set(gone); blds = blds.filter((b) => !g.has(b));
  regrow(t, 0);
  if (S.zone === 5) scatterTrees((t.x0 + t.x1) / 2, (t.y0 + t.y1) / 2, Math.min(t.x1 - t.x0, t.y1 - t.y0) / 2, 40, TREES);
}
function regrow(box, delay) {
  for (const s of segs.values()) if (bbHit(s.bb, { x0: box.x0 - 40, y0: box.y0 - 40, x1: box.x1 + 40, y1: box.y1 + 40 })) delay += fillSeg(s, delay) * 30;
}
function rerollAt() {
  const m = S.mouse, r = 70;
  commit(); reroll++;
  const gone = blds.filter((b) => Math.hypot(b.x - m.x, b.y - m.y) < r);
  const g = new Set(gone); blds = blds.filter((b) => !g.has(b));
  gone.forEach((b) => poof(b.x, b.y, C.cyan));
  regrow({ x0: m.x - r, y0: m.y - r, x1: m.x + r, y1: m.y + r }, 100);
  toast(`Neu gewürfelt: ${gone.length} Häuser ersetzt`);
}
function terraBrush(dt) {
  const m = S.mouse, r = S.brush, W = HN + 1, st = S.strength * dt;
  for (let j = Math.max(0, Math.floor((m.y - r) / CELL)); j <= Math.min(HN, Math.ceil((m.y + r) / CELL)); j++)
    for (let i = Math.max(0, Math.floor((m.x - r) / CELL)); i <= Math.min(HN, Math.ceil((m.x + r) / CELL)); i++) {
      const d = Math.hypot(i * CELL - m.x, j * CELL - m.y);
      if (d > r) continue;
      const w = 1 - smooth(r * 0.3, r, d), k = j * W + i;
      if (S.terra === "raise") H[k] += st * w;
      else if (S.terra === "lower") H[k] -= st * w;
      else if (S.terra === "flat") H[k] = lerp(H[k], S.flatH, Math.min(1, dt * 4 * w));
      else {
        const nb = [H[k - 1] ?? H[k], H[k + 1] ?? H[k], H[k - W] ?? H[k], H[k + W] ?? H[k]];
        H[k] = lerp(H[k], (nb[0] + nb[1] + nb[2] + nb[3]) / 4, Math.min(1, dt * 6 * w));
      }
    }
  terrainVer++;
}

// --- Probefahrt ------------------------------------------------------------------
function toggleCar() {
  if (S.car) { S.car = null; S.follow = false; $("probe").classList.remove("on"); toast("Probefahrt beendet"); return; }
  let best = null, bd = Infinity;
  for (const s of segs.values()) { const n = nearestOnPoly(s.poly, view.x, view.y); if (n.d < bd) { bd = n.d; best = s; } }
  if (!best) return;
  S.car = { seg: best, fwd: true, d: 0, v: 14 }; S.follow = true;
  $("probe").classList.add("on");
  toast("Probefahrt: Im Spiel säßest du jetzt am Steuer. F beendet.");
}
function carStep(dt) {
  const c = S.car;
  if (!c || !segs.has(c.seg.id)) { if (c) toggleCar(); return; }
  c.d += c.v * dt;
  while (c.d > c.seg.len) {
    c.d -= c.seg.len;
    const n = c.fwd ? c.seg.b : c.seg.a, N = nodes.get(n);
    const opts = [...N.s].filter((id) => id !== c.seg.id).map((id) => segs.get(id));
    const next = opts.length ? opts[Math.floor(Math.random() * opts.length)] : c.seg;
    c.fwd = next.a === n; c.seg = next;
  }
}
function carPose() {
  const c = S.car, T = TYPES[c.seg.type];
  const p = pointAtS(c.seg.poly, c.fwd ? c.d : c.seg.len - c.d), dx = c.fwd ? p.dx : -p.dx, dy = c.fwd ? p.dy : -p.dy;
  const off = T.w / 4;
  return { x: p.x - dy * off, y: p.y + dx * off, dx, dy };
}

// --- Bildschleife ----------------------------------------------------------------
let last = performance.now(), fps = 60;
function frame(t) {
  const dt = Math.min(0.05, (t - last) / 1000); last = t; fps = fps * 0.95 + (1 / Math.max(dt, 1e-3)) * 0.05;
  const sp = (S.keys.has("Shift") ? 900 : 380) * dt / view.z;
  if (!S.keys.has("Meta") && !S.keys.has("Control")) {
    const vx = view.x, vy = view.y;
    if (S.keys.has("w") || S.keys.has("ArrowUp")) view.y -= sp;
    if (S.keys.has("s") || S.keys.has("ArrowDown")) view.y += sp;
    if (S.keys.has("a") || S.keys.has("ArrowLeft")) view.x -= sp;
    if (S.keys.has("d") || S.keys.has("ArrowRight")) view.x += sp;
    if (vx !== view.x || vy !== view.y) { S.follow = false; const w = toWorld(S.mouse.sx, S.mouse.sy); S.mouse.x = w.x; S.mouse.y = w.y; updateTool(S.keys.has("Shift")); }
  }
  if (S.down && !S.pan) {
    if (S.tool === "terrain" && S.terra !== "gen") terraBrush(dt);
    if (S.tool === "green" && (S.brushAcc += dt) > 0.06) { S.brushAcc = 0; greenTick(); }
  }
  carStep(dt);
  if (S.car && S.follow) { const p = carPose(); view.x = lerp(view.x, p.x, 0.12); view.y = lerp(view.y, p.y, 0.12); }
  const m = toWorld(S.mouse.sx, S.mouse.sy); S.mouse.x = m.x; S.mouse.y = m.y;
  render(t);
  requestAnimationFrame(frame);
}
function render(t) {
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.fillStyle = "#07040f"; ctx.fillRect(0, 0, cw, ch);
  worldTransform();
  ctx.imageSmoothingEnabled = false;
  ctx.drawImage(terrainImage(), 0, 0, WORLD, WORLD);
  ctx.strokeStyle = "#3a2a60"; ctx.lineWidth = 2 / view.z; ctx.strokeRect(0, 0, WORLD, WORLD);
  const tl = toWorld(0, 0), br = toWorld(cw, ch), vb = { x0: tl.x - 40, y0: tl.y - 40, x1: br.x + 40, y1: br.y + 160 };
  if (view.zones || S.tool === "zone") drawZones(tl, br);
  if (decor) drawDecor(decor);
  const items = [];
  for (const s of segs.values()) if (bbHit(s.bb, vb)) items.push({ poly: s.poly, type: s.type, len: s.len, trimA: trimAt(s.a, s.id), trimB: trimAt(s.b, s.id), id: s.id });
  drawRoads(items);
  const g = S.ghost;
  if (g && g.kind === "road") drawRoads([{ poly: g.poly, type: g.type, len: g.len }], { alpha: 0.75, ghost: true, tint: g.bad ? C.red : null });
  if (g && g.kind === "upgrade") drawRoads([{ poly: g.poly, type: g.type, len: g.len }], { alpha: 0.8, ghost: true });
  if (g && g.kind === "grid" && g.items) drawRoads(g.items, { alpha: 0.6, ghost: true });
  const objs = [];
  const lamps = view.z > 0.6 ? lampsAndAllee(items, objs) : [];
  if (K()) { ctx.globalCompositeOperation = "lighter"; const gl = glow(C.lamp); for (const l of lamps) ctx.drawImage(gl, l.x - 7, l.y - 7, 14, 14); ctx.globalCompositeOperation = "source-over"; }
  for (const b of blds) if (b.x > vb.x0 - 40 && b.x < vb.x1 + 40 && b.y > vb.y0 && b.y < vb.y1) objs.push({ b, key: b.y + Math.max(b.w, b.d) / 2 });
  for (const tr of trees) if (tr.x > vb.x0 && tr.x < vb.x1 && tr.y > vb.y0 && tr.y < vb.y1) objs.push({ tree: true, ...tr, ref: tr, key: tr.y });
  if (g && g.kind === "plant") objs.push({ tree: true, ...g.p, ghostPlant: true, key: g.p.y });
  if (g && g.kind === "bld") objs.push({ b: g.b, ghost: true, key: g.b.y + Math.max(g.b.w, g.b.d) / 2 });
  objs.sort((a, b) => a.key - b.key);
  const vic = new Set(g && g.vic ? [...g.vic.blds, ...g.vic.trees] : []);
  const hov = S.tool === "bulldoze" && S.hover ? S.hover.o : null;
  for (const o of objs) {
    if (o.ghostPlant) { ctx.globalAlpha = 0.75; drawTree(o, t, g.ok ? null : C.red); ctx.globalAlpha = 1; continue; }
    if (o.tree) { const ref = o.ref || o; drawTree(o, t, vic.has(ref) || hov === ref ? C.red : null); continue; }
    if (o.ghost) { ctx.globalAlpha = 0.85; drawBld(o.b, t, g.ok ? null : C.red); ctx.globalAlpha = 1; outline(o.b, g.ok ? C.cyan : C.red); continue; }
    const red = vic.has(o.b) || hov === o.b;
    drawBld(o.b, t, red ? "rgba(255,42,58,0.55)" : null);
    if (red) outline(o.b, C.red);
  }
  if (hov && S.hover.kind === "road") drawRoads([{ poly: hov.poly, type: hov.type, len: hov.len }], { alpha: 0.6, ghost: true, tint: C.red });
  if (S.car) drawCar();
  drawPoofs(t);
  drawOverlay();
  drawLabels(tl, br);
}
function outline(b, col) {
  const cs = corners(b), k = K() * b.h * growOf(b, performance.now());
  ctx.strokeStyle = col; ctx.lineWidth = 1.5 / view.z; ctx.beginPath();
  cs.forEach((p, n) => (n ? ctx.lineTo(p.x, p.y - k) : ctx.moveTo(p.x, p.y - k))); ctx.closePath(); ctx.stroke();
}
function drawZones(tl, br) {
  const i0 = Math.max(0, Math.floor(tl.x / ZCELL)), i1 = Math.min(ZN - 1, Math.floor(br.x / ZCELL));
  const j0 = Math.max(0, Math.floor(tl.y / ZCELL)), j1 = Math.min(ZN - 1, Math.floor(br.y / ZCELL));
  for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
    const z = Z[j * ZN + i];
    if (!z) continue;
    ctx.fillStyle = rgba(ZONES[z].col, 0.13); ctx.fillRect(i * ZCELL, j * ZCELL, ZCELL, ZCELL);
  }
}
function drawCar() {
  const p = carPose(), a = Math.atan2(p.dy, p.dx);
  ctx.save(); ctx.translate(p.x, p.y - 0.8 * K()); ctx.rotate(a);
  ctx.globalCompositeOperation = "lighter";
  const cone = ctx.createLinearGradient(2, 0, 22, 0); cone.addColorStop(0, rgba(C.head, 0.5)); cone.addColorStop(1, rgba(C.head, 0));
  ctx.fillStyle = cone; ctx.beginPath(); ctx.moveTo(2, -0.8); ctx.lineTo(22, -5); ctx.lineTo(22, 5); ctx.lineTo(2, 0.8); ctx.fill();
  ctx.globalCompositeOperation = "source-over";
  ctx.fillStyle = "#3a1030"; ctx.fillRect(-2.2, -1, 4.4, 2);
  ctx.strokeStyle = C.pink; ctx.lineWidth = 0.3; ctx.strokeRect(-2.2, -1, 4.4, 2);
  ctx.fillStyle = C.tail; ctx.fillRect(-2.3, -0.9, 0.3, 0.5); ctx.fillRect(-2.3, 0.4, 0.3, 0.5);
  ctx.restore();
}
function drawPoofs(t) {
  poofs = poofs.filter((p) => t - p.born < 600);
  ctx.globalCompositeOperation = "lighter";
  for (const p of poofs) {
    const a = (t - p.born) / 1000, s = 6 * (1 - a / 0.6);
    ctx.drawImage(glow(p.col), p.x + p.vx * a - s / 2, p.y + p.vy * a - 30 * a * K() - s / 2, s, s);
  }
  ctx.globalCompositeOperation = "source-over";
}
function drawOverlay() {
  const px = 1 / view.z, m = S.mouse;
  ctx.lineWidth = px;
  ctx.setLineDash([6 * px, 6 * px]); ctx.strokeStyle = rgba(C.cyan, 0.55);
  for (const gd of S.guides) { ctx.beginPath(); ctx.moveTo(gd.x - Math.cos(gd.ang) * 2000, gd.y - Math.sin(gd.ang) * 2000); ctx.lineTo(gd.x + Math.cos(gd.ang) * 2000, gd.y + Math.sin(gd.ang) * 2000); ctx.stroke(); }
  ctx.setLineDash([]);
  const g = S.ghost;
  if (g && g.kind === "dir") {
    ctx.strokeStyle = C.cyan; ctx.setLineDash([4 * px, 4 * px]); ctx.beginPath(); ctx.moveTo(S.A.x, S.A.y); ctx.lineTo(g.c.x, g.c.y); ctx.stroke(); ctx.setLineDash([]);
    ring(g.c.x, g.c.y, 5 * px, C.cyan);
  }
  if (g && g.kind === "road" && g.C) { ctx.strokeStyle = rgba(C.cyan, 0.4); ctx.beginPath(); ctx.moveTo(g.A.x, g.A.y); ctx.lineTo(g.C.x, g.C.y); ctx.lineTo(g.B.x, g.B.y); ctx.stroke(); ring(g.C.x, g.C.y, 4 * px, C.cyan); }
  if (S.A) ring(S.A.x, S.A.y, 6 * px, C.ny);
  if (S.snap && S.tool === "road") ring(S.snap.x, S.snap.y, (S.snap.kind === "node" ? 8 : 6) * px, S.snap.kind === "node" ? C.green : C.cyan);
  if (S.tool === "zone" || (S.tool === "green" && S.gMode !== "single") || (S.tool === "terrain" && S.terra !== "gen")) {
    ctx.strokeStyle = S.tool === "zone" ? ZONES[S.zone]?.col || C.white : S.tool === "green" ? C.green : C.orange;
    ctx.beginPath(); ctx.arc(m.x, m.y, S.brush, 0, 7); ctx.stroke();
  }
  if (S.tool === "road" && S.roadMode === "grid" && S.gridFrom) { ctx.strokeStyle = C.cyan; ctx.setLineDash([4 * px, 4 * px]); ctx.strokeRect(S.gridFrom.x, S.gridFrom.y, m.x - S.gridFrom.x, m.y - S.gridFrom.y); ctx.setLineDash([]); }
}
function ring(x, y, r, col) {
  ctx.strokeStyle = col; ctx.lineWidth = 2 / view.z; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.stroke();
}
let zoneLabels = [], zoneLabelKey = "";
function drawLabels(tl, br) {
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  if (view.z > 1.6) return;
  const key = decor ? zoneLabelKey : Z.join("");
  if (key !== zoneLabelKey) {
    zoneLabelKey = key;
    const acc = {};
    for (let j = 0; j < ZN; j++) for (let i = 0; i < ZN; i++) { const z = Z[j * ZN + i]; if (!z) continue; const a = (acc[z] = acc[z] || [0, 0, 0]); a[0] += i; a[1] += j; a[2]++; }
    zoneLabels = Object.entries(acc).map(([z, a]) => ({ z: +z, x: (a[0] / a[2] + 0.5) * ZCELL, y: (a[1] / a[2] + 0.5) * ZCELL }));
  }
  ctx.font = "13px Silk, monospace"; ctx.textAlign = "center";
  for (const l of decor ? areaLabels(decor) : zoneLabels) {
    const p = toScreen(l.x, l.y), n = (l.n || ZONES[l.z].name).toUpperCase();
    if (l.w && l.w * view.z < n.length * 10) continue; // passt nicht ins Gebiet
    ctx.fillStyle = "rgba(5,3,10,0.6)"; const w = ctx.measureText(n).width;
    ctx.fillRect(p.x - w / 2 - 6, p.y - 13, w + 12, 19);
    ctx.fillStyle = ZONES[l.z].col; ctx.fillText(n, p.x, p.y);
  }
}
// Ausgangskarte: echte Gebietsnamen (Mitte des Umrisses, sonst des Rechtecks).
function areaLabels(d) {
  return (d.labels = d.labels || d.areas.map(([z, x0, y0, x1, y1, poly, n]) => {
    const pts = poly.length > 2 ? poly : [[x0, y0], [x1, y1]];
    return { z, n, w: x1 - x0, x: pts.reduce((a, q) => a + q[0], 0) / pts.length, y: pts.reduce((a, q) => a + q[1], 0) / pts.length };
  }));
}
