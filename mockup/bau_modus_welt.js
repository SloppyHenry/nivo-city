"use strict";
// Bau-Modus Mockup: Welt-Daten (Gelände, Viertel, Katalog, Gebäude, Bäume).
// Farben wie src/core/neon_palette.gd.

const WORLD = 1200, HN = 120, CELL = WORLD / HN, ZN = 60, ZCELL = WORLD / ZN;
const C = {
  asphalt: "#15131d", sidewalk: "#2a2536", curb: "#3a3448", white: "#bbbbcc", yellow: "#e0b830",
  roof: "#0b0910", warm: "#ffd38a", cool: "#8fe8ff", mag: "#ff8bf0", dark: "#0d0c16",
  water: "#0b2233", spark: "#6cc7d8", leaf: "#1d3326", leaf2: "#2c4634",
  pink: "#ff2fd0", cyan: "#22e7ff", ny: "#ffe14a", green: "#7cff4f", orange: "#ff6a2a",
  violet: "#a05cff", red: "#ff2a3a", lamp: "#ffc070", head: "#fff6dd", tail: "#ff1830",
};
const NEONS = [C.pink, C.cyan, C.ny, C.green, C.orange, C.violet];

const TYPES = {
  gasse: { name: "Gasse", w: 5, sw: 1.5, col: C.violet, mark: "none", minR: 8, info: "1 Spur · Altstadt" },
  stadt: { name: "Stadtstraße", w: 8, sw: 3, col: C.cyan, mark: "dash", minR: 12, info: "2 Spuren · Gehweg 3 m" },
  allee: { name: "Allee", w: 9, sw: 5, col: C.green, mark: "dash", minR: 20, trees: true, info: "2 Spuren · Baumreihe" },
  boulevard: { name: "Boulevard", w: 16, sw: 4, col: C.orange, mark: "double", minR: 40, median: true, info: "4 Spuren · Mittelstreifen" },
  schnell: { name: "Schnellstraße", w: 14, sw: 0, col: C.pink, mark: "double", minR: 120, info: "4 Spuren · ohne Gehweg" },
};

const ZONES = [
  null,
  { name: "Türmeviertel", col: C.cyan },
  { name: "Altstadt", col: C.ny },
  { name: "Werkviertel", col: C.orange },
  { name: "Bahnhofsviertel", col: C.pink },
  { name: "Park", col: C.green },
];

// Echte Modelle aus assets/models (Vorschaubilder aus assets/textures/building_thumbs).
// Grundfläche und Höhe sind für das Mockup geschätzt; im Spiel kämen sie aus GlbMeta.
const CAT = [
  { k: "hochhaeuser__mt_stufe", n: "Stufenturm", z: 1, w: 24, d: 24, h: 95, s: "tower" },
  { k: "hochhaeuser__artdeco", n: "Art-déco-Turm", z: 1, w: 22, d: 22, h: 110, s: "tower" },
  { k: "hochhaeuser__buero_glas", n: "Büro Glas", z: 1, w: 26, d: 20, h: 70, s: "tower" },
  { k: "hochhaeuser__hotel_neon", n: "Hotel Neon", z: 1, w: 20, d: 20, h: 60, s: "tower", sign: true },
  { k: "hochhaeuser__mt_nadel", n: "Nadelturm", z: 1, w: 16, d: 16, h: 130, s: "tower" },
  { k: "hochhaeuser__mt_scheibe", n: "Scheibenhaus", z: 1, w: 30, d: 14, h: 75, s: "tower" },
  { k: "altstadt__haus_fachwerk", n: "Fachwerkhaus", z: 2, w: 10, d: 12, h: 12, s: "old" },
  { k: "altstadt__haus_schmal", n: "Schmales Haus", z: 2, w: 7, d: 12, h: 14, s: "old" },
  { k: "altstadt__haus_erker", n: "Erkerhaus", z: 2, w: 11, d: 13, h: 15, s: "old" },
  { k: "altstadt__haus_bar", n: "Bar", z: 2, w: 9, d: 12, h: 11, s: "old", sign: true },
  { k: "altstadt__haus_mansard", n: "Mansardhaus", z: 2, w: 12, d: 13, h: 16, s: "old" },
  { k: "industrie__giesserei", n: "Gießerei", z: 3, w: 34, d: 24, h: 14, s: "works" },
  { k: "industrie__tanklager", n: "Tanklager", z: 3, w: 28, d: 26, h: 10, s: "tanks" },
  { k: "industrie__walzwerk", n: "Walzwerk", z: 3, w: 38, d: 22, h: 16, s: "works" },
  { k: "industrie__ladekai", n: "Ladekai", z: 3, w: 24, d: 16, h: 8, s: "works" },
  { k: "bahnhofsviertel__hotel_luna", n: "Hotel Luna", z: 4, w: 16, d: 14, h: 26, s: "mid", sign: true },
  { k: "bahnhofsviertel__spielhalle", n: "Spielhalle", z: 4, w: 18, d: 14, h: 10, s: "mid", sign: true },
  { k: "bahnhofsviertel__motel", n: "Motel", z: 4, w: 22, d: 12, h: 8, s: "mid", sign: true },
  { k: "bahnhofsviertel__pfandhaus", n: "Pfandhaus", z: 4, w: 10, d: 12, h: 12, s: "mid" },
  { k: "kulturmeile__theater", n: "Theater", z: 0, w: 30, d: 24, h: 18, s: "mid", sign: true },
  { k: "kulturmeile__cafe", n: "Café", z: 0, w: 10, d: 10, h: 8, s: "old", sign: true },
  { k: "oeffentlich__kirche", n: "Kirche", z: 0, w: 16, d: 30, h: 28, s: "old" },
  { k: "oeffentlich__feuerwache", n: "Feuerwache", z: 0, w: 22, d: 18, h: 10, s: "mid" },
  { k: "industrie__kuehlturm", n: "Kühlturm", z: 0, w: 24, d: 24, h: 34, s: "tanks" },
];
const TREES = [
  { k: "baeume__platane", n: "Platane", r: 4.5, h: 12 },
  { k: "baeume__linde", n: "Linde", r: 4, h: 11 },
  { k: "baeume__kiefer", n: "Kiefer", r: 3, h: 14 },
  { k: "baeume__kirsche", n: "Kirsche", r: 3.2, h: 7, glow: C.mag },
  { k: "baeume__neonbaum", n: "Neonbaum", r: 3.5, h: 9, glow: C.cyan },
];
const thumb = (k) => `../assets/textures/${k.startsWith("baeume") ? "greenery" : "building"}_thumbs/${k}.png`;

// --- Zufall mit Startwert -------------------------------------------------
function hash(a, b, c, d) {
  let h = (a * 374761393 + b * 668265263 + (c | 0) * 982451653 + (d | 0) * 2246822519) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function vnoise(x, y, s) {
  const i = Math.floor(x), j = Math.floor(y), fx = x - i, fy = y - j;
  const u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  const a = hash(i, j, s), b = hash(i + 1, j, s), c = hash(i, j + 1, s), d = hash(i + 1, j + 1, s);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
const lerp = (a, b, t) => a + (b - a) * t;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const smooth = (e0, e1, x) => { const t = clamp((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t); };

// --- Gelände (Höhenkarte, wie später als 16-Bit-PNG) ----------------------
let H = new Float32Array((HN + 1) * (HN + 1));
let terrainVer = 1;
const riverX = (y) => 250 + y * 0.12 + 45 * Math.sin(y / 150);

function genTerrain() {
  for (let j = 0; j <= HN; j++) for (let i = 0; i <= HN; i++) {
    const x = i * CELL, y = j * CELL;
    let h = 6 + 10 * vnoise(x / 260, y / 260, 1) + 4 * vnoise(x / 90, y / 90, 2);
    const dx = x - 1010, dy = y - 170;
    h += 38 * Math.exp(-(dx * dx + dy * dy) / (2 * 170 * 170));
    const f = smooth(470, 330, Math.hypot(x - 640, y - 600));
    h = lerp(h, 8, f * 0.85);
    const d = Math.abs(x - riverX(y));
    h = d < 26 ? -3 : Math.min(h, -1 + (d - 26) * 0.2);
    H[j * (HN + 1) + i] = h;
  }
  terrainVer++;
}
function hAt(x, y) {
  const fx = clamp(x / CELL, 0, HN - 0.001), fy = clamp(y / CELL, 0, HN - 0.001);
  const i = Math.floor(fx), j = Math.floor(fy), u = fx - i, v = fy - j, W = HN + 1;
  const a = H[j * W + i], b = H[j * W + i + 1], c = H[(j + 1) * W + i], d = H[(j + 1) * W + i + 1];
  return lerp(lerp(a, b, u), lerp(c, d, u), v);
}

// --- Viertel ---------------------------------------------------------------
let Z = new Uint8Array(ZN * ZN);
function genZones() {
  for (let j = 0; j < ZN; j++) for (let i = 0; i < ZN; i++) {
    const x = (i + 0.5) * ZCELL, y = (j + 0.5) * ZCELL;
    let z = 0;
    if (Math.hypot(x - 1010, y - 170) < 190) z = 5;
    else if (x < riverX(y) - 34 && y > 80 && y < 1120 && x > 40) z = 2;
    else if (x > 850 && x < 1170 && y > 360 && y < 940) z = 3;
    else if (y > 790 && y < 1010 && x > 370 && x < 850) z = 4;
    else if (Math.hypot(x - 612, y - 528) < 175) z = 1;
    else if (x > 360 && x < 850 && y > 270 && y < 790) z = 2;
    Z[j * ZN + i] = z;
  }
}
const zoneAt = (x, y) => {
  const i = Math.floor(x / ZCELL), j = Math.floor(y / ZCELL);
  return i < 0 || j < 0 || i >= ZN || j >= ZN ? 0 : Z[j * ZN + i];
};

// --- Gebäude und Bäume ------------------------------------------------------
let blds = [], trees = [], poofs = [];
let reroll = 0;
const now = () => performance.now();

function corners(b) {
  const c = Math.cos(b.ang), s = Math.sin(b.ang), w = b.w / 2, d = b.d / 2;
  return [[-w, -d], [w, -d], [w, d], [-w, d]].map(([lx, ly]) => ({ x: b.x + lx * c - ly * s, y: b.y + lx * s + ly * c }));
}
function inOBB(b, px, py, pad = 0) {
  const c = Math.cos(b.ang), s = Math.sin(b.ang), dx = px - b.x, dy = py - b.y;
  return Math.abs(dx * c + dy * s) <= b.w / 2 + pad && Math.abs(-dx * s + dy * c) <= b.d / 2 + pad;
}
function obbOverlap(a, b) {
  if (Math.hypot(a.x - b.x, a.y - b.y) > (a.w + a.d + b.w + b.d) * 0.71) return false;
  const ca = corners(a), cb = corners(b);
  for (const ang of [a.ang, a.ang + Math.PI / 2, b.ang, b.ang + Math.PI / 2]) {
    const ax = Math.cos(ang), ay = Math.sin(ang);
    const pa = ca.map((p) => p.x * ax + p.y * ay), pb = cb.map((p) => p.x * ax + p.y * ay);
    if (Math.max(...pa) < Math.min(...pb) + 0.3 || Math.max(...pb) < Math.min(...pa) + 0.3) return false;
  }
  return true;
}
// Prüfpunkte einer Grundfläche: Ecken, Kantenmitten, Mitte.
function probePts(b) {
  const cs = corners(b), pts = cs.slice();
  for (let i = 0; i < 4; i++) pts.push({ x: (cs[i].x + cs[(i + 1) % 4].x) / 2, y: (cs[i].y + cs[(i + 1) % 4].y) / 2 });
  pts.push({ x: b.x, y: b.y });
  return pts;
}
function fits(b, ignore) {
  const cs = corners(b);
  for (const p of cs) {
    if (p.x < 4 || p.y < 4 || p.x > WORLD - 4 || p.y > WORLD - 4) return false;
  }
  const hs = cs.map((p) => hAt(p.x, p.y));
  if (Math.min(...hs) < 0.3 || Math.max(...hs) - Math.min(...hs) > 5) return false;
  for (const o of blds) if (o !== ignore && obbOverlap(o, b)) return false;
  return !roadHitsBox(b);
}
function pickModel(zone, r) {
  const list = CAT.filter((m) => m.z === zone);
  if ((zone === 2 || zone === 4) && r < 0.06) return CAT.filter((m) => m.z === 0 && m.s !== "tanks")[Math.floor(r * 50) % 4];
  if (zone === 3 && r < 0.05) return CAT.find((m) => m.k === "industrie__kuehlturm");
  return list[Math.floor(hash(r * 1e6, 7, zone) * list.length)];
}
function makeBld(m, x, y, ang, side, seed, delay) {
  const hv = m.s === "tower" ? 0.75 + 0.5 * hash(seed, 3) : 0.9 + 0.2 * hash(seed, 3);
  return { x, y, w: m.w, d: m.d, h: m.h * hv, ang, fy: -side, m, seed, born: now() + (delay || 0) };
}

// Häuser entlang einer Straße wachsen lassen (beide Seiten), nur in Vierteln.
function fillSeg(s, delay0 = 0) {
  const T = TYPES[s.type];
  if (T.sw === 0 || !s.poly) return 0;
  const off = T.w / 2 + T.sw + 0.8, margin = 9;
  let n = 0, delay = delay0;
  for (const side of [1, -1]) {
    let d = margin;
    while (d < s.len - margin) {
      const p = pointAtS(s.poly, d);
      const nx = -p.dy * side, ny = p.dx * side;
      const zone = zoneAt(p.x + nx * (off + 8), p.y + ny * (off + 8));
      if (!zone || zone === 5) { d += 6; continue; }
      const r = hash(s.id * 13 + side, Math.round(d), reroll, 11);
      const m = pickModel(zone, r);
      if (d + m.w > s.len - margin) { d += 4; continue; }
      const q = pointAtS(s.poly, d + m.w / 2);
      const qx = -q.dy * side, qy = q.dx * side;
      const b = makeBld(m, q.x + qx * (off + m.d / 2), q.y + qy * (off + m.d / 2), Math.atan2(q.dy, q.dx), side, Math.floor(r * 1e9), delay);
      if (fits(b)) { blds.push(b); n++; delay += 35; d += m.w + 1.2 + 3 * hash(r * 1e5, 2); }
      else d += 3;
    }
  }
  return n;
}
function scatterTrees(cx, cy, rad, count, kinds) {
  let n = 0;
  for (let k = 0; k < count * 4 && n < count; k++) {
    const a = Math.random() * Math.PI * 2, r = rad * Math.sqrt(Math.random());
    const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r;
    const t = kinds[Math.floor(Math.random() * kinds.length)];
    if (x < 3 || y < 3 || x > WORLD - 3 || y > WORLD - 3 || hAt(x, y) < 0.3) continue;
    if (roadNear(x, y, t.r * 0.6)) continue;
    if (blds.some((b) => inOBB(b, x, y, t.r * 0.5))) continue;
    if (trees.some((o) => Math.abs(o.x - x) < 5 && Math.abs(o.y - y) < 5)) continue;
    trees.push({ x, y, r: t.r * (0.8 + 0.4 * Math.random()), h: t.h, t, born: now() + n * 8 });
    n++;
  }
  return n;
}
function poof(x, y, col) {
  for (let i = 0; i < 10; i++) {
    const a = Math.random() * Math.PI * 2, v = 6 + Math.random() * 14;
    poofs.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, col, born: now() });
  }
}

// Höhenkarte entlang einer Straße ebnen (Bankett eben, weicher Fuß). Wasser bleibt Brücke.
function conformTerrain(s) {
  const T = TYPES[s.type], a = nodes.get(s.a), b = nodes.get(s.b);
  const inner = T.w / 2 + T.sw + 2, outer = inner + 14, W = HN + 1;
  const bb = s.bb;
  const i0 = Math.max(0, Math.floor((bb.x0 - outer) / CELL)), i1 = Math.min(HN, Math.ceil((bb.x1 + outer) / CELL));
  const j0 = Math.max(0, Math.floor((bb.y0 - outer) / CELL)), j1 = Math.min(HN, Math.ceil((bb.y1 + outer) / CELL));
  for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) {
    const k = j * W + i;
    if (H[k] < 0) continue;
    const near = nearestOnPoly(s.poly, i * CELL, j * CELL);
    if (near.d > outer) continue;
    const target = Math.max(0.5, lerp(a.h, b.h, near.s / s.len));
    const w = near.d < inner ? 1 : 1 - smooth(inner, outer, near.d);
    H[k] = lerp(H[k], target, w);
  }
  terrainVer++;
}
