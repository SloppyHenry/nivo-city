"use strict";
// Bau-Modus Mockup: Zeichnen (Gelände, Straßen mit echter Breite, Gebäude als Klötze mit Fenstern).

const cv = document.getElementById("map"), ctx = cv.getContext("2d");
const view = { x: 640, y: 560, z: 1, mode: "neon", zones: false, contours: false };
let cw = 0, ch = 0, dpr = 1;
const K = () => (view.mode === "neon" ? 0.55 : 0);

function resize() {
  dpr = Math.min(2, window.devicePixelRatio || 1);
  cw = cv.clientWidth; ch = cv.clientHeight;
  cv.width = Math.round(cw * dpr); cv.height = Math.round(ch * dpr);
}
const toWorld = (sx, sy) => ({ x: (sx - cw / 2) / view.z + view.x, y: (sy - ch / 2) / view.z + view.y });
const toScreen = (wx, wy) => ({ x: (wx - view.x) * view.z + cw / 2, y: (wy - view.y) * view.z + ch / 2 });
function worldTransform() {
  ctx.setTransform(dpr * view.z, 0, 0, dpr * view.z, dpr * (cw / 2 - view.x * view.z), dpr * (ch / 2 - view.y * view.z));
}
const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
function rgba(hex, a) { const [r, g, b] = rgb(hex); return `rgba(${r},${g},${b},${a})`; }

// --- Gelände als Pixelbild (eine Zelle = ein Pixel, 8 m) ---------------------
const tcv = document.createElement("canvas");
tcv.width = HN; tcv.height = HN;
let tKey = "";
function terrainImage() {
  const key = terrainVer + view.mode + view.contours;
  if (key === tKey) return tcv;
  tKey = key;
  if (tcv.width !== HN) { tcv.width = HN; tcv.height = HN; }
  const tc = tcv.getContext("2d"), img = tc.createImageData(HN, HN), W = HN + 1, plan = view.mode === "plan";
  const lo = rgb(plan ? "#1a1730" : "#0f1517"), hi = rgb(plan ? "#2c2848" : "#1f2c25"), wa = rgb(C.water);
  for (let j = 0; j < HN; j++) for (let i = 0; i < HN; i++) {
    const a = H[j * W + i], b = H[j * W + i + 1], c = H[(j + 1) * W + i], d = H[(j + 1) * W + i + 1];
    const h = (a + b + c + d) / 4, k = (j * HN + i) * 4;
    let col;
    if (h < 0) {
      const sp = hash(i, j, 5) > 0.93 ? 0.35 : 0;
      col = wa.map((v, n) => v + (rgb(C.spark)[n] - v) * sp);
    } else {
      const gx = (b + d - a - c) / (2 * CELL), gy = (c + d - a - b) / (2 * CELL);
      const dot = (0.5 * gx + 0.5 * gy + 0.7) / Math.hypot(gx, gy, 1) / 0.995;
      const shade = 0.45 + 0.75 * dot, t = clamp(h / 45, 0, 1);
      col = lo.map((v, n) => (v + (hi[n] - v) * t) * shade * 1.15);
      if (view.contours && Math.floor(h / 4) !== Math.floor((b + d) / 8)) col = col.map((v) => v + 26);
    }
    img.data[k] = col[0]; img.data[k + 1] = col[1]; img.data[k + 2] = col[2]; img.data[k + 3] = 255;
  }
  tc.putImageData(img, 0, 0);
  return tcv;
}

// Leuchtpunkt-Sprite für Laternen, Fenster-Glow und Autos.
const glowCache = {};
function glow(col) {
  if (glowCache[col]) return glowCache[col];
  const g = document.createElement("canvas"); g.width = g.height = 64;
  const c = g.getContext("2d"), rg = c.createRadialGradient(32, 32, 0, 32, 32, 32);
  rg.addColorStop(0, rgba(col, 0.55)); rg.addColorStop(0.35, rgba(col, 0.18)); rg.addColorStop(1, rgba(col, 0));
  c.fillStyle = rg; c.fillRect(0, 0, 64, 64);
  return (glowCache[col] = g);
}

// --- Straßen ------------------------------------------------------------------
function pathPoly(pts, from = 0, to = Infinity) {
  ctx.beginPath();
  const L = pts[pts.length - 1].s;
  if (from <= 0 && to >= L) { pts.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); return; }
  const a = pointAtS(pts, from); ctx.moveTo(a.x, a.y);
  for (const p of pts) if (p.s > from && p.s < to) ctx.lineTo(p.x, p.y);
  const b = pointAtS(pts, Math.min(to, L)); ctx.lineTo(b.x, b.y);
}
function offsetPoly(pts, off) {
  return pts.map((p, i) => {
    const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
    const L = Math.hypot(b.x - a.x, b.y - a.y) || 1;
    return { x: p.x - ((b.y - a.y) / L) * off, y: p.y + ((b.x - a.x) / L) * off, t: p.t, s: p.s };
  });
}
function trimAt(nodeId, selfId) {
  const N = nodes.get(nodeId);
  if (!N || N.s.size < 3) return 0;
  let m = 0;
  for (const id of N.s) if (id !== selfId) m = Math.max(m, TYPES[segs.get(id).type].w / 2);
  return m + 1.5;
}
// items: [{poly, type, len, trimA, trimB}]
function drawRoads(items, o = {}) {
  const neon = view.mode === "neon";
  ctx.lineCap = "round"; ctx.lineJoin = "round";
  ctx.globalAlpha = o.alpha ?? 1;
  for (const it of items) { // Brücken: Schatten und Pfeiler über Wasser
    const T = TYPES[it.type];
    for (let d = 0; d < it.len; d += 4) {
      const p = pointAtS(it.poly, d);
      if (hAt(p.x, p.y) >= 0) continue;
      ctx.fillStyle = "rgba(0,0,0,0.45)";
      ctx.fillRect(p.x - T.w / 2 + 3, p.y + 4, T.w + 2 * T.sw, 4.5);
      if (Math.round(d) % 24 < 4) { ctx.fillStyle = C.curb; ctx.fillRect(p.x - 1, p.y, 2, 7); }
    }
  }
  for (const it of items) { const T = TYPES[it.type]; if (!T.sw) continue; ctx.strokeStyle = o.tint || C.sidewalk; ctx.lineWidth = T.w + 2 * T.sw; pathPoly(it.poly); ctx.stroke(); }
  for (const it of items) { const T = TYPES[it.type]; ctx.strokeStyle = o.tint || (neon ? T.col : rgba(T.col, 0.8)); ctx.lineWidth = T.w + 0.7; pathPoly(it.poly); ctx.stroke(); }
  for (const it of items) { const T = TYPES[it.type]; ctx.strokeStyle = C.asphalt; ctx.lineWidth = T.w; pathPoly(it.poly); ctx.stroke(); }
  if (!o.ghost) for (const N of nodes.values()) {
    if (N.s.size < 3) continue;
    let r = 0; for (const id of N.s) r = Math.max(r, TYPES[segs.get(id).type].w / 2);
    ctx.fillStyle = C.asphalt; ctx.beginPath(); ctx.arc(N.x, N.y, r + 0.2, 0, Math.PI * 2); ctx.fill();
  }
  if (view.z < 0.7) { ctx.globalAlpha = 1; return; }
  for (const it of items) drawMarkings(it);
  ctx.globalAlpha = 1;
}
function drawMarkings(it) {
  const T = TYPES[it.type], from = it.trimA || 0, to = it.len - (it.trimB || 0);
  if (to - from < 2) return;
  ctx.setLineDash([]);
  if (T.median) {
    ctx.strokeStyle = "#16281d"; ctx.lineWidth = 2; pathPoly(it.poly, from + 2, to - 2); ctx.stroke();
  } else if (T.mark === "double") {
    ctx.strokeStyle = C.yellow; ctx.lineWidth = 0.22;
    for (const off of [-0.35, 0.35]) { pathPoly(offsetPoly(it.poly, off), from, to); ctx.stroke(); }
  }
  ctx.strokeStyle = C.white; ctx.lineWidth = 0.22; ctx.setLineDash([3, 4]);
  if (T.mark === "dash" && !T.median) { pathPoly(it.poly, from, to); ctx.stroke(); }
  if (T.w >= 14) for (const off of [-T.w / 4, T.w / 4]) { pathPoly(offsetPoly(it.poly, off), from, to); ctx.stroke(); }
  ctx.setLineDash([]);
  if (T.sw) for (const [d, trim] of [[from, it.trimA], [to, it.trimB]]) { // Zebrastreifen
    if (!trim) continue;
    const p = pointAtS(it.poly, d < it.len / 2 ? d + 1.2 : d - 1.2);
    ctx.strokeStyle = "rgba(187,187,204,0.75)"; ctx.lineWidth = 0.5; ctx.beginPath();
    for (let k = -T.w / 2 + 0.6; k <= T.w / 2 - 0.5; k += 1) {
      const cx = p.x - p.dy * k, cy = p.y + p.dx * k;
      ctx.moveTo(cx - p.dx * 1.2, cy - p.dy * 1.2); ctx.lineTo(cx + p.dx * 1.2, cy + p.dy * 1.2);
    }
    ctx.stroke();
  }
}
function lampsAndAllee(items, objs) {
  const lamps = [];
  for (const it of items) {
    const T = TYPES[it.type];
    if (!T.sw) continue;
    const from = (it.trimA || 0) + 4, to = it.len - (it.trimB || 0) - 4;
    for (let d = from; d < to; d += T.trees ? 10 : 26) {
      const p = pointAtS(it.poly, d);
      for (const side of [1, -1]) {
        const off = T.trees ? T.w / 2 + T.sw / 2 : T.w / 2 + 0.7;
        const x = p.x - p.dy * off * side, y = p.y + p.dx * off * side;
        if (T.trees) objs.push({ tree: true, x, y, r: 2.6, h: 9, t: TREES[1], born: 0, key: y });
        else lamps.push({ x, y });
      }
    }
  }
  return lamps;
}

// --- Gebäude --------------------------------------------------------------------
const STYLE = {
  tower: { wall: "#16202a", win: [C.cool, C.mag, C.cool, C.warm], lit: 0.55 },
  old: { wall: "#241a24", win: [C.warm, C.warm, "#ffb070"], lit: 0.45, roof: "#33202a" },
  mid: { wall: "#201a2e", win: [C.warm, C.mag], lit: 0.5 },
  works: { wall: "#1b1713", win: ["#ffb070"], lit: 0.18, roof: "#15131a" },
  tanks: { wall: "#191c24", win: [C.ny], lit: 0.08, roof: "#20242e" },
};
const growOf = (o, t) => { if (!o.born) return 1; const g = clamp((t - o.born) / 450, 0, 1); return g * g * (3 - 2 * g); };

function prism(cs, h0, h1, st, b, k, tint) {
  const o0 = h0 * k, o1 = h1 * k, cx = b.x, cy = b.y;
  for (let i = 0; i < 4; i++) {
    const e0 = cs[i], e1 = cs[(i + 1) % 4];
    const mx = (e0.x + e1.x) / 2 - cx, my = (e0.y + e1.y) / 2 - cy;
    if (my <= 0.01 * Math.hypot(mx, my)) continue;
    const side = Math.abs(mx) / Math.hypot(mx, my);
    ctx.fillStyle = tint || st.wall; ctx.beginPath();
    ctx.moveTo(e0.x, e0.y - o0); ctx.lineTo(e1.x, e1.y - o0); ctx.lineTo(e1.x, e1.y - o1); ctx.lineTo(e0.x, e0.y - o1); ctx.closePath(); ctx.fill();
    if (side > 0.5) { ctx.fillStyle = "rgba(0,0,0,0.28)"; ctx.fill(); }
    if (tint || view.z < 0.9) continue;
    const L = Math.hypot(e1.x - e0.x, e1.y - e0.y), cols = Math.max(1, Math.floor(L / 3)), rows = Math.max(1, Math.floor((h1 - h0) / 3.4));
    const ux = (e1.x - e0.x) / L, uy = (e1.y - e0.y) / L, half = (L / cols) * 0.26;
    ctx.lineWidth = ((o1 - o0) / rows) * 0.42;
    const byCol = {};
    for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
      const hv = hash(b.seed, i * 97 + r, c, h0 | 0);
      if (hv > st.lit) continue;
      const col = st.win[Math.floor(hash(b.seed, r, c, 9) * st.win.length)];
      const px = e0.x + ux * (L * (c + 0.5) / cols), py = e0.y + uy * (L * (c + 0.5) / cols) - o0 - (o1 - o0) * (r + 0.5) / rows;
      (byCol[col] = byCol[col] || []).push(px - ux * half, py - uy * half, px + ux * half, py + uy * half);
    }
    for (const col in byCol) {
      const a = byCol[col]; ctx.strokeStyle = col; ctx.beginPath();
      for (let n = 0; n < a.length; n += 4) { ctx.moveTo(a[n], a[n + 1]); ctx.lineTo(a[n + 2], a[n + 3]); }
      ctx.stroke();
    }
  }
  const roof = cs.map((p) => ({ x: p.x, y: p.y - o1 }));
  ctx.fillStyle = tint || st.roof || C.roof; ctx.beginPath();
  roof.forEach((p, n) => (n ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); ctx.closePath(); ctx.fill();
  return roof;
}
function shrink(b, f) { return corners({ ...b, w: b.w * f, d: b.d * f }); }
function drawBld(b, t, tint) {
  const g = growOf(b, t);
  if (g <= 0) return;
  const k = K(), st = STYLE[b.m.s], h = b.h * g, cs = corners(b), neon = NEONS[b.seed % 6];
  if (!k) { // Plan-Ansicht: Grundriss in Viertelfarbe
    const zc = ZONES[b.m.z] ? ZONES[b.m.z].col : C.violet;
    ctx.fillStyle = tint || rgba(zc, 0.35); ctx.strokeStyle = tint || zc; ctx.lineWidth = 0.4; ctx.beginPath();
    cs.forEach((p, n) => (n ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); ctx.closePath(); ctx.fill(); ctx.stroke();
    return;
  }
  let roof;
  if (b.m.s === "tower" && b.seed % 3 !== 0) {
    prism(cs, 0, h * 0.62, st, b, k, tint);
    roof = prism(shrink(b, 0.72), h * 0.62, h, st, b, k, tint);
  } else roof = prism(cs, 0, h, st, b, k, tint);
  if (tint) return;
  ctx.lineWidth = 0.45;
  if (b.m.s === "tower") {
    ctx.strokeStyle = neon; ctx.beginPath(); roof.forEach((p, n) => (n ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); ctx.closePath(); ctx.stroke();
    if (b.seed % 2 && (t + b.seed) % 1600 < 800) { const p = roof[0], q = roof[2]; ctx.globalCompositeOperation = "lighter"; ctx.drawImage(glow(C.red), (p.x + q.x) / 2 - 3, (p.y + q.y) / 2 - 3, 6, 6); ctx.globalCompositeOperation = "source-over"; }
  } else if (b.m.s === "old") {
    const a = lp(roof[0], roof[3], 0.5), c = lp(roof[1], roof[2], 0.5);
    ctx.strokeStyle = "#4a2c36"; ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(c.x, c.y); ctx.stroke();
  } else if (b.m.s === "works") {
    ctx.strokeStyle = "#2a2430";
    for (let f = 0.1; f < 1; f += 0.15) { const a = lp(roof[0], roof[1], f), c = lp(roof[3], roof[2], f); ctx.beginPath(); ctx.moveTo(a.x, a.y); ctx.lineTo(c.x, c.y); ctx.stroke(); }
  } else if (b.m.s === "tanks") {
    ctx.strokeStyle = "#3a4050"; ctx.fillStyle = "#262a36";
    for (const [u, v] of [[0.28, 0.28], [0.72, 0.28], [0.28, 0.72], [0.72, 0.72]]) {
      const p = lp(lp(roof[0], roof[1], u), lp(roof[3], roof[2], u), v);
      ctx.beginPath(); ctx.arc(p.x, p.y, Math.min(b.w, b.d) * 0.2, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
    }
  }
  if (b.m.sign) { // Neon-Schild an der Straßenseite
    const f = lp(cs[b.fy < 0 ? 0 : 3], cs[b.fy < 0 ? 1 : 2], 0.5);
    const top = Math.min(h * 0.85, 22) * k, bot = Math.min(h * 0.35, 6) * k;
    ctx.globalCompositeOperation = "lighter";
    ctx.strokeStyle = rgba(neon, 0.35); ctx.lineWidth = 2.6; ctx.beginPath(); ctx.moveTo(f.x, f.y - bot); ctx.lineTo(f.x, f.y - top); ctx.stroke();
    ctx.strokeStyle = neon; ctx.lineWidth = 1; ctx.stroke();
    ctx.globalCompositeOperation = "source-over";
  }
}
function drawTree(o, t, tint) {
  const g = growOf(o, t);
  if (g <= 0) return;
  const k = K(), r = o.r * (0.4 + 0.6 * g), kind = (o.t && o.t.kind) || "tree", glowCol = o.t && o.t.glow;
  if (kind === "flower") { // kleine Farbtupfer
    ctx.fillStyle = tint || (o.t.col || C.ny);
    for (let i = 0; i < 6; i++) { const a = hash(o.seed || 1, i, 1) * 7, d = r * Math.sqrt(hash(o.seed || 1, i, 2)); ctx.fillRect(o.x + Math.cos(a) * d - 0.25, o.y + Math.sin(a) * d - 0.25 - o.h * k, 0.5, 0.5); }
    if (glowCol && !tint && k) { ctx.globalCompositeOperation = "lighter"; ctx.drawImage(glow(glowCol), o.x - r * 1.6, o.y - r * 1.6, r * 3.2, r * 3.2); ctx.globalCompositeOperation = "source-over"; }
    return;
  }
  if (!k) { ctx.fillStyle = tint || rgba(kind === "bush" ? C.leaf2 : C.green, 0.45); ctx.beginPath(); ctx.arc(o.x, o.y, r * 0.8, 0, 7); ctx.fill(); return; }
  ctx.fillStyle = "rgba(0,0,0,0.35)"; ctx.beginPath(); ctx.ellipse(o.x + 1, o.y + 0.6, r * 0.8, r * 0.45, 0, 0, 7); ctx.fill();
  let cy;
  if (kind === "bush") cy = o.y - o.h * k * 0.5 * g;
  else {
    ctx.strokeStyle = "#241a14"; ctx.lineWidth = 0.6; ctx.beginPath(); ctx.moveTo(o.x, o.y); ctx.lineTo(o.x, o.y - o.h * k * 0.45 * g); ctx.stroke();
    cy = o.y - o.h * k * 0.7 * g;
  }
  ctx.fillStyle = tint || (o.t && o.t.col) || C.leaf; ctx.beginPath(); ctx.arc(o.x, cy, r, 0, 7); ctx.fill();
  ctx.fillStyle = tint || C.leaf2; ctx.beginPath(); ctx.arc(o.x - r * 0.3, cy - r * 0.3, r * 0.55, 0, 7); ctx.fill();
  if (glowCol && !tint) { ctx.globalCompositeOperation = "lighter"; ctx.drawImage(glow(glowCol), o.x - r * 2, cy - r * 2, r * 4, r * 4); ctx.globalCompositeOperation = "source-over"; }
}

// Plandetails der Ausgangskarte: Plätze, Parkwege, Gleise (im Spiel eigene Ebenen im Bau-Modus).
function strokePts(pts, w, col, dash) {
  ctx.beginPath(); pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)));
  ctx.lineWidth = w; ctx.strokeStyle = col; ctx.setLineDash(dash || []); ctx.stroke(); ctx.setLineDash([]);
}
function drawDecor(d) {
  ctx.lineCap = "round"; ctx.lineJoin = "round";
  for (const [x, y, rx, ry, ang] of d.plazas) {
    if (!rx) continue;
    ctx.beginPath(); ctx.ellipse(x, y, rx, ry, ang, 0, Math.PI * 2);
    ctx.fillStyle = C.sidewalk; ctx.fill(); ctx.lineWidth = 1; ctx.strokeStyle = rgba(C.cyan, 0.35); ctx.stroke();
  }
  for (const p of d.paths) strokePts(p, 2.4, "#3b3550", [5, 3]);
  for (const p of d.tracks) { strokePts(p, 4.2, "#4a4458"); strokePts(p, 2.6, "#141019"); strokePts(p, 3.4, rgba(C.violet, 0.25), [0.6, 2]); }
}
