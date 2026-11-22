"use strict";
// Bau-Modus Mockup: Grün (Einzeln, Pinsel mit Dichte/Vielfalt, Entfernen) und Gelände-Generator.

// --- Pflanzen (echte Modelle aus assets/models, Vorschaubilder greenery_thumbs) ------
const PLANTS = [
  { k: "baeume__platane", n: "Platane", kind: "tree", r: 4.5, h: 12 },
  { k: "baeume__linde", n: "Linde", kind: "tree", r: 4, h: 11 },
  { k: "baeume__ahorn", n: "Ahorn", kind: "tree", r: 4, h: 10 },
  { k: "baeume__birke", n: "Birke", kind: "tree", r: 2.6, h: 11 },
  { k: "baeume__kiefer", n: "Kiefer", kind: "tree", r: 3, h: 14 },
  { k: "baeume__fichte", n: "Fichte", kind: "tree", r: 2.8, h: 15 },
  { k: "baeume__kirsche", n: "Kirsche", kind: "tree", r: 3.2, h: 7, glow: C.mag },
  { k: "baeume__neonbaum", n: "Neonbaum", kind: "tree", r: 3.5, h: 9, glow: C.cyan },
  { k: "buesche__kugelbusch", n: "Kugelbusch", kind: "bush", r: 1.3, h: 1.6 },
  { k: "buesche__flieder", n: "Flieder", kind: "bush", r: 1.6, h: 2.5, col: "#6a4a90" },
  { k: "buesche__bambus", n: "Bambus", kind: "bush", r: 1.4, h: 4 },
  { k: "buesche__leuchtbusch", n: "Leuchtbusch", kind: "bush", r: 1.3, h: 1.8, glow: C.green },
  { k: "blumen__tulpen", n: "Tulpen", kind: "flower", r: 1.2, h: 0.4, col: C.red },
  { k: "blumen__lavendel", n: "Lavendel", kind: "flower", r: 1.2, h: 0.5, col: C.violet },
  { k: "blumen__beet_neon", n: "Neonbeet", kind: "flower", r: 1.5, h: 0.4, col: C.pink, glow: C.pink },
  { k: "blumen__leuchtpilze", n: "Leuchtpilze", kind: "flower", r: 1, h: 0.3, col: C.cyan, glow: C.cyan },
  { k: "gras__ziergras", n: "Ziergras", kind: "flower", r: 1.1, h: 0.8, col: "#4a6a3a" },
];
const P = (k) => PLANTS.findIndex((p) => p.k.endsWith(k));
const GREEN_MIX = [
  { n: "Park", sel: [P("platane"), P("linde"), P("kugelbusch"), P("tulpen")], d: 8, v: 70 },
  { n: "Wald", sel: [P("kiefer"), P("fichte"), P("birke"), P("ahorn")], d: 25, v: 50 },
  { n: "Neon-Garten", sel: [P("neonbaum"), P("kirsche"), P("leuchtbusch"), P("beet_neon"), P("leuchtpilze")], d: 14, v: 90 },
  { n: "Wiese", sel: [P("ziergras"), P("lavendel"), P("tulpen")], d: 35, v: 80 },
];
Object.assign(S, { gMode: "brush", plantSel: [0], density: 8, variety: 50, nextPlant: null });

// Dichte = Pflanzen je 100 m² (Slider 1–40 → 0,1–4). Vielfalt 0 = nur erste Art, gleiche Größe.
function pickPlant() {
  const sel = S.plantSel.length ? S.plantSel : [0], v = S.variety / 100;
  let w = sel.map((_, i) => v + (i === 0 ? 1 - v : 0)), sum = w.reduce((a, b) => a + b, 0), r = Math.random() * sum, i = 0;
  while (r > w[i] && i < w.length - 1) r -= w[i++];
  return { t: PLANTS[sel[i]], scale: 1 + (Math.random() - 0.5) * 0.7 * v };
}
function makePlant(x, y, pick) {
  return { x, y, t: pick.t, r: pick.t.r * pick.scale, h: pick.t.h * pick.scale, born: now(), seed: Math.floor(Math.random() * 1e9) };
}
function plantFits(p, spacing) {
  if (p.x < 2 || p.y < 2 || p.x > WORLD - 2 || p.y > WORLD - 2 || hAt(p.x, p.y) < 0.3) return false;
  if (roadNear(p.x, p.y, p.t.kind === "tree" ? p.r * 0.5 : 0.2)) return false;
  if (blds.some((b) => inOBB(b, p.x, p.y, p.t.kind === "tree" ? p.r * 0.4 : 0.3))) return false;
  const min = Math.max(spacing || 0, (p.r + 0.5) * 0.8);
  return !trees.some((o) => Math.abs(o.x - p.x) < min && Math.abs(o.y - p.y) < min && Math.hypot(o.x - p.x, o.y - p.y) < Math.min(min, (o.r + p.r) * 0.8 + (spacing ? spacing * 0.3 : 0)));
}
function plantGhost() {
  if (S.gMode !== "single") { S.ghost = null; return; }
  S.nextPlant = S.nextPlant || pickPlant();
  const p = makePlant(S.mouse.x, S.mouse.y, S.nextPlant);
  p.born = 0;
  S.ghost = { kind: "plant", p, ok: plantFits(p, 0) };
}
function plantClick() {
  const g = S.ghost;
  if (S.gMode === "single") {
    if (!g || !g.ok) { toast("Hier passt keine Pflanze: Straße, Haus, Wasser oder zu dicht.", true); return; }
    commit(); trees.push({ ...g.p, born: now() }); S.nextPlant = pickPlant(); return;
  }
  commit(); S.brushAcc = 1;
}
// Pinsel füllt bis zur eingestellten Dichte auf; Entfernen räumt den Kreis.
function greenTick() {
  const m = S.mouse, r = S.brush;
  if (S.gMode === "erase" || S.keys.has("Shift")) { trees = trees.filter((o) => Math.hypot(o.x - m.x, o.y - m.y) > r); return; }
  if (S.gMode !== "brush") return;
  const d = S.density / 10, target = (d * Math.PI * r * r) / 100, spacing = Math.sqrt(100 / d) * 0.55;
  const inside = trees.filter((o) => Math.hypot(o.x - m.x, o.y - m.y) < r).length;
  let need = Math.min(Math.ceil(target - inside), Math.ceil(target * 0.2) + 2);
  for (let k = 0; k < need * 6 && need > 0; k++) {
    const a = Math.random() * Math.PI * 2, rr = r * Math.sqrt(Math.random());
    const p = makePlant(m.x + Math.cos(a) * rr, m.y + Math.sin(a) * rr, pickPlant());
    if (plantFits(p, spacing)) { trees.push(p); need--; }
  }
}
function greenStrip(st, sub) {
  sub.append(...subButtons([["single", "Einzeln", "1"], ["brush", "Pinsel", "2"], ["erase", "Entfernen", "3"]], S.gMode, (id) => { S.gMode = id; S.ghost = null; buildDock(); updateHint(); }));
  const ctl = el("div", { cls: "sub" });
  ctl.append(slider("Pinsel", 6, 80, S.brush, (v) => (S.brush = v)));
  ctl.append(slider("Dichte", 1, 40, S.density, (v) => { S.density = v; dLab.textContent = densityText(); }));
  const dLab = el("span", { cls: "note" }, densityText());
  ctl.append(dLab, slider("Vielfalt", 0, 100, S.variety, (v) => { S.variety = v; S.nextPlant = null; }));
  st.append(ctl);
  const mixes = el("div", { cls: "sub" }, el("label", {}, "Mischungen"));
  for (const mx of GREEN_MIX) mixes.append(el("button", { on: { click: () => { S.plantSel = mx.sel.slice(); S.density = mx.d; S.variety = mx.v; S.gMode = "brush"; S.nextPlant = null; buildDock(); toast(`Mischung ${mx.n}: ${mx.sel.length} Arten`); } } }, mx.n));
  st.append(mixes);
  PLANTS.forEach((p, i) => {
    const on = S.plantSel.includes(i), pos = S.plantSel.indexOf(i);
    const c = card(p.n, on ? (pos === 0 ? "Hauptart" : "in der Mischung") : p.kind === "tree" ? "Baum" : p.kind === "bush" ? "Busch" : "Blumen", imgOf(p.k), on, (e) => {
      if (e.shiftKey || e.metaKey || e.ctrlKey) S.plantSel = on ? S.plantSel.filter((q) => q !== i) : [...S.plantSel, i];
      else S.plantSel = [i];
      S.nextPlant = null; buildDock();
    });
    st.append(c);
  });
}
const densityText = () => `${(S.density / 10).toFixed(1).replace(".", ",")} je 100 m² · ${S.plantSel.length} ${S.plantSel.length === 1 ? "Art" : "Arten"}`;

// --- Gelände-Generator ---------------------------------------------------------------
const sc = () => WORLD / 1200; // Formen wurden für 1,2 km entworfen
const TERRA_PRESETS = [
  { id: "neontal", n: "Neontal heute", relief: 0.2, rough: 0.3, river: 0, sea: 0, flat: 0, terrace: 0, erode: 0 },
  { id: "tal", n: "Flusstal", relief: 1, rough: 0.5, river: 0.55, sea: 0, flat: 0.6, terrace: 0, erode: 0.4 },
  { id: "kueste", n: "Küstenstadt", relief: 0.8, rough: 0.5, river: 0.3, sea: 0.25, flat: 0.5, terrace: 0, erode: 0.3 },
  { id: "huegel", n: "Hügelstadt", relief: 1.3, rough: 0.6, river: 0.2, sea: 0, flat: 0.35, terrace: 0.4, erode: 0.5 },
  { id: "kessel", n: "Bergkessel", relief: 1.5, rough: 0.7, river: 0.4, sea: 0, flat: 0.7, terrace: 0, erode: 0.6 },
  { id: "delta", n: "Flussdelta", relief: 0.4, rough: 0.4, river: 0.8, sea: 0.1, flat: 0.45, terrace: 0, erode: 0.2 },
];
const gen = { ...TERRA_PRESETS[0], seed: 1, dirty: false };

function genRiverX(p, y, i) {
  const s = p.seed, base = WORLD * (0.3 + 0.25 * hash(s, i, 7));
  const spread = p.id === "delta" ? (i - 1) * (y / WORLD) * WORLD * 0.35 : 0;
  return base + spread + (40 + 60 * hash(s, i, 8)) * sc() * Math.sin(y / ((130 + 60 * hash(s, i, 9)) * sc()) + 6 * hash(s, i, 10));
}
const rivers = (p) => (p.river < 0.05 ? 0 : p.id === "delta" ? 3 : 1);
function fbm(x, y, p) {
  let a = 1, f = 1 / 320, sum = 0, norm = 0;
  const pers = 0.35 + 0.35 * p.rough;
  for (let o = 0; o < 4; o++) { sum += a * vnoise(x * f + 31 * o, y * f, p.seed * 17 + o); norm += a; a *= pers; f *= 2; }
  return sum / norm;
}
function terraShape(p, x, y) {
  const u = x / WORLD, v = y / WORLD, s = p.seed;
  if (p.id === "neontal") return 3 + 4 * smooth(0, WORLD, y); // heute: fast eben, leichtes Gefälle nach Norden
  if (p.id === "tal") return 3 + 55 * smooth(0.04, 0.5, Math.abs(x - genRiverX(p, y, 0)) / WORLD);
  if (p.id === "kueste") return (u * 0.8 + v * 0.6 + 0.15 * (vnoise(x / 260, y / 260, s + 9) - 0.5) - 0.5) * 110;
  if (p.id === "kessel") return 4 + 80 * smooth(0.5, 1.15, Math.hypot(u - 0.5, v - 0.5) * 2);
  if (p.id === "delta") return 1 + 9 * (1 - v);
  let h = 4;
  for (let i = 0; i < 6; i++) {
    const hx = WORLD * (0.1 + 0.8 * hash(s, i, 1)), hy = WORLD * (0.1 + 0.8 * hash(s, i, 2)), r = (110 + 150 * hash(s, i, 3)) * sc();
    h += (18 + 30 * hash(s, i, 4)) * Math.exp(-((x - hx) ** 2 + (y - hy) ** 2) / (2 * r * r));
  }
  return h;
}
// Grundform: Form + Rauschen, Meer senkt ab, Stadtfläche wird eben.
function terraBase(p, x, y) {
  let h = terraShape(p, x, y) * (0.4 + 0.6 * p.relief) + p.relief * 24 * (fbm(x, y, p) - 0.45);
  h -= p.sea * 30;
  const R = (100 + 340 * p.flat) * sc(), d = Math.hypot(x - WORLD * 0.52, y - WORLD * 0.5);
  if (p.flat > 0) h = lerp(h, Math.max(6, Math.min(h, 14)), smooth(R, R * 0.55, d));
  return h;
}
// Danach: Flüsse eingraben, Terrassen (Pixel-Stufen).
function terraPost(p, x, y, h) {
  const w = (8 + 30 * p.river) * Math.sqrt(sc());
  const k = NEONTAL.canal; // Kanal am Nordrand des Kerns
  if (p.id === "neontal" && x > k[0] - 2 && x < k[2] + 2 && y > k[1] - 2 && y < k[3] + 2) h = -3;
  for (let i = 0; i < rivers(p); i++) {
    const d = Math.abs(x - genRiverX(p, y, i));
    h = d < w ? Math.min(h, -3) : Math.min(h, -1 + (d - w) * 0.3);
  }
  if (p.terrace > 0 && h > 0) h = lerp(h, Math.round(h / 4) * 4, p.terrace);
  return Math.max(h, -8);
}
function erode(A, n, it) { // Verwittern: steile Kanten rutschen ab (thermische Erosion)
  for (let k = 0; k < it; k++) for (let j = 1; j < n - 1; j++) for (let i = 1; i < n - 1; i++) {
    const c = j * n + i;
    let lo = c, ld = 0;
    for (const o of [-1, 1, -n, n]) { const dd = A[c] - A[c + o]; if (dd > ld) { ld = dd; lo = c + o; } }
    if (ld > 2.2) { const m = (ld - 2.2) * 0.3; A[c] -= m; A[lo] += m; }
  }
}
function generateTerrain() {
  const W = HN + 1;
  for (let j = 0; j <= HN; j++) for (let i = 0; i <= HN; i++) H[j * W + i] = terraBase(gen, i * CELL, j * CELL);
  erode(H, W, Math.round(gen.erode * 25));
  for (let j = 0; j <= HN; j++) for (let i = 0; i <= HN; i++) H[j * W + i] = terraPost(gen, i * CELL, j * CELL, H[j * W + i]);
  terrainVer++;
}
function terraFinish() {
  gen.dirty = false;
  for (const s of segs.values()) { for (const id of [s.a, s.b]) { const n = nodes.get(id); n.h = Math.max(0.5, hAt(n.x, n.y)); } }
  for (const s of segs.values()) conformTerrain(s);
  const wet = (o) => hAt(o.x, o.y) < 0.2;
  const gone = blds.filter((b) => corners(b).some((p) => hAt(p.x, p.y) < 0.2));
  gone.forEach((b) => poof(b.x, b.y, C.spark));
  const g = new Set(gone); blds = blds.filter((b) => !g.has(b)); trees = trees.filter((t) => !wet(t));
}
function terraChange(fn, finish) {
  if (!gen.dirty) { commit(); gen.dirty = true; }
  fn(); generateTerrain();
  if (finish) terraFinish();
}
function presetPreview(pr) {
  const c = el("canvas", { width: 88, height: 46 }), g = c.getContext("2d"), img = g.createImageData(88, 46), p = { ...pr, seed: gen.seed };
  for (let j = 0; j < 46; j++) for (let i = 0; i < 88; i++) {
    const x = (i / 88) * WORLD, y = ((j + 21) / 88) * WORLD, h = terraPost(p, x, y, terraBase(p, x, y)), k = (j * 88 + i) * 4;
    const col = h < 0 ? [20, 60, 90] : [30 + h * 2.2, 50 + h * 2, 42 + h * 1.4];
    img.data[k] = col[0]; img.data[k + 1] = col[1]; img.data[k + 2] = col[2]; img.data[k + 3] = 255;
  }
  g.putImageData(img, 0, 0);
  return c;
}
function genSlider(label, key, max = 1) {
  const i = el("input", { type: "range", min: 0, max: 100, value: Math.round((gen[key] / max) * 100), "aria-label": label });
  i.addEventListener("input", () => terraChange(() => (gen[key] = (+i.value / 100) * max), false));
  i.addEventListener("change", () => terraFinish());
  return el("label", {}, label, i);
}
function terrainStrip(st, sub) {
  sub.append(...subButtons([["raise", "Heben", "1"], ["lower", "Senken", "2"], ["smooth", "Glätten", "3"], ["flat", "Ebnen", "4"], ["gen", "Generator", "5"]], S.terra, (id) => { S.terra = id; gen.dirty = false; buildDock(); updateHint(); }));
  if (S.terra !== "gen") {
    st.append(el("div", { cls: "sub" }, slider("Pinsel", 20, 200, S.brush, (v) => (S.brush = v)), slider("Stärke", 1, 20, S.strength, (v) => (S.strength = v))));
    st.append(el("div", { cls: "note" }, el("b", {}, "Straßen ebnen ihren Streifen selbst. "), "Wasser entsteht unter 0 m; Straßen darüber werden Brücken. ", el("b", {}, "5"), " öffnet den Generator."));
    return;
  }
  for (const pr of TERRA_PRESETS) st.append(card(pr.n, "Vorlage", presetPreview(pr), gen.id === pr.id, () => { terraChange(() => Object.assign(gen, pr), true); buildDock(); toast(`Gelände: ${pr.n}`); }));
  st.append(el("div", { cls: "sub" }, genSlider("Relief", "relief", 1.6), genSlider("Rauheit", "rough"), genSlider("Fluss", "river"), genSlider("Meer", "sea", 0.6)));
  st.append(el("div", { cls: "sub" }, genSlider("Stadtfläche", "flat"), genSlider("Terrassen", "terrace"), genSlider("Verwittern", "erode"),
    el("button", { on: { click: () => { terraChange(() => gen.seed++, true); buildDock(); toast(`Neu gewürfelt (Startwert ${gen.seed})`); } } }, "Würfeln", el("kbd", {}, "N"))));
  st.append(el("div", { cls: "sub" },
    el("button", { on: { click: () => { commit(); nodes = new Map(); segs = new Map(); blds = []; trees = []; toast("Karte leer: jetzt Straßen ziehen (R)"); } } }, "Karte leeren"),
    el("button", { on: { click: () => toast("Im Spiel: 16-Bit-Höhenkarte (PNG/EXR) laden, z. B. aus Gaea, Gullywash oder World Machine") } }, "Höhenkarte laden"),
    el("button", { on: { click: () => toast("Im Spiel: Höhenkarte als 16-Bit-PNG speichern (Quelle für Godot)") } }, "Speichern")));
}
