"use strict";
// Bau-Modus Mockup: Straßennetz als Knoten + Segmente (quadratische Bézier-Kurven).
// Das Netz selbst ist die Quelle, keine Override-Liste über einem Generator.

let nodes = new Map(), segs = new Map(), nid = 1, sid = 1;

function addNode(x, y) {
  const n = { id: nid++, x, y, h: Math.max(0.5, hAt(x, y)), s: new Set() };
  nodes.set(n.id, n);
  return n.id;
}
function addSeg(a, b, type, c) {
  const s = { id: sid++, a, b, type, c: c ? { x: c.x, y: c.y } : null };
  segs.set(s.id, s);
  nodes.get(a).s.add(s.id);
  nodes.get(b).s.add(s.id);
  buildPoly(s);
  return s;
}
function delSeg(id, keepNodes) {
  const s = segs.get(id);
  if (!s) return;
  segs.delete(id);
  for (const n of [s.a, s.b]) {
    const N = nodes.get(n);
    if (N) { N.s.delete(id); if (N.s.size === 0 && !keepNodes) nodes.delete(n); }
  }
}

// --- Kurvengeometrie --------------------------------------------------------
const qpt = (a, c, b, t) => { const u = 1 - t; return { x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y }; };
const lp = (a, b, t) => ({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });

function samplePoly(a, c, b) {
  const pts = [];
  const n = c ? Math.max(6, Math.ceil((Math.hypot(c.x - a.x, c.y - a.y) + Math.hypot(b.x - c.x, b.y - c.y)) / 4)) : 1;
  let len = 0;
  for (let i = 0; i <= n; i++) {
    const t = i / n, p = c ? qpt(a, c, b, t) : lp(a, b, t);
    if (i) len += Math.hypot(p.x - pts[i - 1].x, p.y - pts[i - 1].y);
    pts.push({ x: p.x, y: p.y, t, s: len });
  }
  return pts;
}
function bboxOf(pts, pad = 0) {
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  for (const p of pts) { x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y); x1 = Math.max(x1, p.x); y1 = Math.max(y1, p.y); }
  return { x0: x0 - pad, y0: y0 - pad, x1: x1 + pad, y1: y1 + pad };
}
function buildPoly(s) {
  const a = nodes.get(s.a), b = nodes.get(s.b);
  s.poly = samplePoly(a, s.c, b);
  s.len = s.poly[s.poly.length - 1].s;
  s.bb = bboxOf(s.poly, TYPES[s.type].w / 2 + TYPES[s.type].sw);
}
function pointAtS(poly, d) {
  d = clamp(d, 0, poly[poly.length - 1].s);
  let i = 1;
  while (i < poly.length - 1 && poly[i].s < d) i++;
  const p = poly[i - 1], q = poly[i], L = q.s - p.s || 1e-6, u = (d - p.s) / L;
  return { x: p.x + (q.x - p.x) * u, y: p.y + (q.y - p.y) * u, dx: (q.x - p.x) / L, dy: (q.y - p.y) / L, t: p.t + (q.t - p.t) * u };
}
function nearestOnPoly(poly, x, y) {
  let best = { d: Infinity };
  for (let i = 0; i < poly.length - 1; i++) {
    const p = poly[i], q = poly[i + 1], vx = q.x - p.x, vy = q.y - p.y, L2 = vx * vx + vy * vy || 1e-9;
    const u = clamp(((x - p.x) * vx + (y - p.y) * vy) / L2, 0, 1);
    const px = p.x + vx * u, py = p.y + vy * u, d = Math.hypot(x - px, y - py);
    if (d < best.d) best = { d, x: px, y: py, t: p.t + (q.t - p.t) * u, s: p.s + (q.s - p.s) * u };
  }
  return best;
}
// Kleinster Kurvenradius der Bézier-Kurve (Infinity bei Geraden).
function minRadius(a, c, b) {
  if (!c) return Infinity;
  let r = Infinity;
  const ax = 2 * (b.x - 2 * c.x + a.x), ay = 2 * (b.y - 2 * c.y + a.y);
  for (let t = 0; t <= 1.0001; t += 0.05) {
    const vx = 2 * (1 - t) * (c.x - a.x) + 2 * t * (b.x - c.x), vy = 2 * (1 - t) * (c.y - a.y) + 2 * t * (b.y - c.y);
    const v = Math.hypot(vx, vy), k = Math.abs(vx * ay - vy * ax) / (v * v * v || 1e-9);
    if (k > 1e-6) r = Math.min(r, 1 / k);
  }
  return r;
}
function segX(p1, p2, p3, p4) {
  const d = (p2.x - p1.x) * (p4.y - p3.y) - (p2.y - p1.y) * (p4.x - p3.x);
  if (Math.abs(d) < 1e-9) return null;
  const u = ((p3.x - p1.x) * (p4.y - p3.y) - (p3.y - p1.y) * (p4.x - p3.x)) / d;
  const v = ((p3.x - p1.x) * (p2.y - p1.y) - (p3.y - p1.y) * (p2.x - p1.x)) / d;
  if (u < 0 || u > 1 || v < 0 || v > 1) return null;
  return { u, v, x: p1.x + u * (p2.x - p1.x), y: p1.y + u * (p2.y - p1.y) };
}
const bbHit = (a, b) => a.x0 <= b.x1 && b.x0 <= a.x1 && a.y0 <= b.y1 && b.y0 <= a.y1;
function polyHits(P, Q) {
  const out = [];
  for (let i = 0; i < P.length - 1; i++) for (let j = 0; j < Q.length - 1; j++) {
    const h = segX(P[i], P[i + 1], Q[j], Q[j + 1]);
    if (h) out.push({ x: h.x, y: h.y, tP: lerp(P[i].t, P[i + 1].t, h.u), sP: lerp(P[i].s, P[i + 1].s, h.u), tQ: lerp(Q[j].t, Q[j + 1].t, h.v) });
  }
  return out;
}

// --- Bauen -------------------------------------------------------------------
// Teilt ein Segment bei t; Rückgabe: neue Knoten-ID.
function splitSeg(s, t, pos) {
  const a = nodes.get(s.a), b = nodes.get(s.b);
  const p = pos || (s.c ? qpt(a, s.c, b, t) : lp(a, b, t));
  const n = addNode(p.x, p.y);
  nodes.get(n).h = lerp(a.h, b.h, t);
  const c1 = s.c ? lp(a, s.c, t) : null, c2 = s.c ? lp(s.c, b, t) : null;
  delSeg(s.id, true);
  addSeg(s.a, n, s.type, c1);
  addSeg(n, s.b, s.type, c2);
  return n;
}
// Endpunkt-Beschreibung {x,y,node?,seg?,t?} in einen Knoten auflösen.
function resolveEnd(e) {
  if (e.node && nodes.has(e.node)) return e.node;
  if (e.seg) {
    const s = segs.get(e.seg) || [...segs.values()].find((q) => nearestOnPoly(q.poly, e.x, e.y).d < 1.5);
    if (s) { const near = nearestOnPoly(s.poly, e.x, e.y); return splitSeg(s, near.t, { x: near.x, y: near.y }); }
  }
  return addNode(e.x, e.y);
}
// Legt eine Straße an: Kreuzungen mit dem Bestand werden Knoten. Rückgabe: neue Segmente.
function placeRoad(type, A, B, ctrl) {
  const a = resolveEnd(A), b = resolveEnd(B);
  if (a === b) return [];
  let pending = [{ a, b, c: ctrl ? { x: ctrl.x, y: ctrl.y } : null }];
  const done = [];
  for (let guard = 0; pending.length && guard < 400; guard++) {
    const P = pending.pop();
    const pa = nodes.get(P.a), pb = nodes.get(P.b);
    const poly = samplePoly(pa, P.c, pb), bb = bboxOf(poly, 1);
    let hit = null;
    for (const E of segs.values()) {
      if (!bbHit(bb, E.bb)) continue;
      for (const h of polyHits(poly, E.poly)) {
        if (Math.hypot(h.x - pa.x, h.y - pa.y) < 4 || Math.hypot(h.x - pb.x, h.y - pb.y) < 4) continue;
        hit = { E, h };
        break;
      }
      if (hit) break;
    }
    if (!hit) { done.push(P); continue; }
    const { E, h } = hit, ea = nodes.get(E.a), eb = nodes.get(E.b);
    let m;
    if (Math.hypot(h.x - ea.x, h.y - ea.y) < 4) m = E.a;
    else if (Math.hypot(h.x - eb.x, h.y - eb.y) < 4) m = E.b;
    else m = splitSeg(E, h.tQ, { x: h.x, y: h.y });
    const c1 = P.c ? lp(pa, P.c, h.tP) : null, c2 = P.c ? lp(P.c, pb, h.tP) : null;
    if (m !== P.a) pending.push({ a: P.a, b: m, c: c1 });
    if (m !== P.b) pending.push({ a: m, b: P.b, c: c2 });
  }
  const out = [];
  for (const P of done) {
    const pa = nodes.get(P.a), pb = nodes.get(P.b);
    if (Math.hypot(pa.x - pb.x, pa.y - pb.y) < 1.5) continue;
    const dup = [...pa.s].some((id) => { const s = segs.get(id); return (s.a === P.b || s.b === P.b) && !s.c && !P.c; });
    if (!dup) out.push(addSeg(P.a, P.b, type, P.c));
  }
  return out;
}
// Löscht ein Segment; gerade, gleichartige Reste werden wieder ein Stück.
function removeRoad(id) {
  const s = segs.get(id);
  if (!s) return;
  delSeg(id);
  for (const n of [s.a, s.b]) mergeNode(n);
}
function mergeNode(n) {
  const N = nodes.get(n);
  if (!N || N.s.size !== 2) return;
  const [s1, s2] = [...N.s].map((i) => segs.get(i));
  if (s1.c || s2.c || s1.type !== s2.type) return;
  const o1 = s1.a === n ? s1.b : s1.a, o2 = s2.a === n ? s2.b : s2.a;
  const A = nodes.get(o1), B = nodes.get(o2);
  const cross = (N.x - A.x) * (B.y - A.y) - (N.y - A.y) * (B.x - A.x);
  if (Math.abs(cross) / (Math.hypot(B.x - A.x, B.y - A.y) || 1) > 0.5) return;
  delSeg(s1.id, true); delSeg(s2.id, true);
  nodes.delete(n);
  addSeg(o1, o2, s1.type, null);
}

// --- Abfragen ---------------------------------------------------------------
function roadNear(x, y, pad) {
  for (const s of segs.values()) {
    const T = TYPES[s.type], r = T.w / 2 + T.sw + pad;
    if (x < s.bb.x0 - pad || x > s.bb.x1 + pad || y < s.bb.y0 - pad || y > s.bb.y1 + pad) continue;
    if (nearestOnPoly(s.poly, x, y).d < r) return s;
  }
  return null;
}
function roadHitsBox(b, polys) {
  for (const p of probePts(b)) if (roadNear(p.x, p.y, 0.3)) return true;
  for (const s of polys || segs.values()) for (const p of s.poly) if (inOBB(b, p.x, p.y)) return true;
  return false;
}
// Gebäude/Bäume, die ein Straßenstück (Polylinie + Typ) überdeckt.
function victims(poly, type) {
  const T = TYPES[type], r = T.w / 2 + T.sw + 0.5, bb = bboxOf(poly, r + 40);
  const hitB = blds.filter((b) => b.x > bb.x0 && b.x < bb.x1 && b.y > bb.y0 && b.y < bb.y1 &&
    (probePts(b).some((p) => nearestOnPoly(poly, p.x, p.y).d < r) || poly.some((p) => inOBB(b, p.x, p.y, r * 0.7))));
  const hitT = trees.filter((t) => t.x > bb.x0 && t.x < bb.x1 && t.y > bb.y0 && t.y < bb.y1 && nearestOnPoly(poly, t.x, t.y).d < r + 1);
  return { blds: hitB, trees: hitT };
}
function nodeDirs(n) {
  const N = nodes.get(n), out = [];
  if (!N) return out;
  for (const id of N.s) {
    const s = segs.get(id), p = s.a === n ? s.poly[1] : s.poly[s.poly.length - 2];
    out.push(Math.atan2(N.y - p.y, N.x - p.x));
  }
  return out;
}

// --- Verlauf -------------------------------------------------------------------
const past = [], future = [];
function snapshot() {
  return {
    nodes: [...nodes.values()].map((n) => ({ id: n.id, x: n.x, y: n.y, h: n.h })),
    segs: [...segs.values()].map((s) => ({ id: s.id, a: s.a, b: s.b, type: s.type, c: s.c })),
    blds: blds.map((b) => ({ ...b, born: 0 })), trees: trees.map((t) => ({ ...t, born: 0 })),
    Z: Z.slice(), H: H.slice(), nid, sid, reroll,
  };
}
function restore(st) {
  nodes = new Map(); segs = new Map();
  for (const n of st.nodes) nodes.set(n.id, { ...n, s: new Set() });
  for (const s of st.segs) {
    const q = { ...s }; segs.set(q.id, q);
    nodes.get(q.a).s.add(q.id); nodes.get(q.b).s.add(q.id); buildPoly(q);
  }
  blds = st.blds.map((b) => ({ ...b })); trees = st.trees.map((t) => ({ ...t }));
  Z = st.Z.slice(); H = st.H.slice(); nid = st.nid; sid = st.sid; reroll = st.reroll;
  terrainVer++;
}
function commit() { past.push(snapshot()); if (past.length > 60) past.shift(); future.length = 0; }
function undo() { if (!past.length) return false; future.push(snapshot()); restore(past.pop()); return true; }
function redo() { if (!future.length) return false; past.push(snapshot()); restore(future.pop()); return true; }
