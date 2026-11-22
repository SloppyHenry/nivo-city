"use strict";
// Bau-Modus Mockup: Karten als Spielinhalt (neu anlegen, speichern, laden, Spielbarkeit prüfen).
// Im Spiel lägen Karten unter user://karten/<name>/ (Netz, Höhenkarte als 16-Bit-PNG, Viertel, Objekte).

const MAP_INDEX = "neonpixel.karten";

function store(key, val) {
  try { if (val === undefined) return localStorage.getItem(key); if (val === null) localStorage.removeItem(key); else localStorage.setItem(key, val); return true; }
  catch (e) { return null; }
}
function mapList() { try { return JSON.parse(store(MAP_INDEX) || "[]"); } catch (e) { return []; } }

function serializeMap() {
  return {
    v: 1, size: WORLD, name: mapName, date: new Date().toISOString(), gen: { ...gen, dirty: false },
    nodes: [...nodes.values()].map((n) => [n.id, +n.x.toFixed(2), +n.y.toFixed(2), +n.h.toFixed(2)]),
    segs: [...segs.values()].map((s) => [s.id, s.a, s.b, s.type, s.c ? [+s.c.x.toFixed(2), +s.c.y.toFixed(2)] : null]),
    blds: blds.map((b) => [b.m.k, +b.x.toFixed(2), +b.y.toFixed(2), +b.ang.toFixed(4), +b.h.toFixed(1), b.fy, b.seed]),
    trees: trees.map((t) => [t.t.k, +t.x.toFixed(2), +t.y.toFixed(2), +t.r.toFixed(2), +t.h.toFixed(2), t.seed || 0]),
    decor: !!decor, Z: Array.from(Z), H: Array.from(H, (v) => Math.round(v * 10) / 10), nid, sid,
  };
}
function loadMap(d) {
  setWorld(d.size || 1200); nodes = new Map(); segs = new Map();
  for (const [id, x, y, h] of d.nodes) nodes.set(id, { id, x, y, h, s: new Set() });
  for (const [id, a, b, type, c] of d.segs) {
    const s = { id, a, b, type, c: c ? { x: c[0], y: c[1] } : null };
    segs.set(id, s); nodes.get(a).s.add(id); nodes.get(b).s.add(id); buildPoly(s);
  }
  blds = d.blds.map(([k, x, y, ang, h, fy, seed]) => { const m = CAT.find((q) => q.k === k) || CAT[0]; return { x, y, w: m.w, d: m.d, h, ang, fy, m, seed, born: 0 }; });
  trees = d.trees.map(([k, x, y, r, h, seed]) => ({ x, y, r, h, seed, t: PLANTS.find((p) => p.k === k) || PLANTS[0], born: 0 }));
  Z = Uint8Array.from(d.Z); H = Float32Array.from(d.H); nid = d.nid; sid = d.sid;
  decor = d.decor ? NEONTAL : null;
  Object.assign(gen, d.gen); mapName = d.name; terrainVer++;
  past.length = 0; future.length = 0; cancelRoad();
}
function saveMap() {
  const json = JSON.stringify(serializeMap());
  if (store("neonpixel.karte." + mapName, json) === null) { toast("Speichern geht in diesem Browser nicht (Speicher gesperrt).", true); return; }
  const list = mapList().filter((m) => m.name !== mapName);
  list.unshift({ name: mapName, date: new Date().toISOString(), kb: Math.round(json.length / 1024), blds: blds.length, km: +(totalKm()).toFixed(1) });
  store(MAP_INDEX, JSON.stringify(list));
  toast(`„${mapName}“ gespeichert (${Math.round(json.length / 1024)} KB)`);
}
const totalKm = () => [...segs.values()].reduce((a, s) => a + s.len, 0) / 1000;

function newMap(name, preset, seed, start, size) {
  setWorld(size); mapName = name || "Neue Karte";
  Object.assign(gen, preset, { seed, dirty: false });
  nodes = new Map(); segs = new Map(); blds = []; trees = []; decor = null;
  generateTerrain();
  if (start === "achsen") {
    // Nord-Süd-Achse dort, wo sie am weitesten von Flüssen entfernt liegt; Ost-West quert sie als Brücke.
    let c = WORLD / 2, best = -1;
    for (let f = 0.3; f <= 0.71; f += 0.05) {
      let d = Infinity;
      for (let i = 0; i < rivers(gen); i++) d = Math.min(d, Math.abs(WORLD * f - genRiverX(gen, WORLD / 2, i)));
      if (d > best) { best = d; c = WORLD * f; }
    }
    cityRoad("boulevard", [40, WORLD / 2], [WORLD - 40, WORLD / 2]);
    cityRoad("boulevard", [c, 40], [c, WORLD - 40]);
    for (const s of segs.values()) conformTerrain(s);
  }
  past.length = 0; future.length = 0; cancelRoad();
  view.x = WORLD / 2; view.y = WORLD / 2; view.z = clamp(Math.min(cw, ch) / (WORLD * 1.1), 0.15, 2);
  setTool(start === "leer" ? "terrain" : "road");
  toast(start === "leer" ? "Leere Karte: Gelände formen, dann Straßen ziehen (R) und Viertel malen (Z)." : "Hauptachsen stehen. Jetzt Straßen ziehen (R) und Viertel malen (Z), damit Häuser wachsen.");
}

// --- Dialog „Karten“ ------------------------------------------------------------------
const mapDlg = el("div", { cls: "hud", id: "karten", role: "dialog", "aria-modal": "true", "aria-label": "Karten" });
document.body.append(mapDlg);
let newSel = { preset: TERRA_PRESETS[1], seed: 7, start: "achsen", size: 2000 };
const SIZES = [[1000, "1 km"], [2000, "2 km"], [3000, "3 km (wie Neontal)"]];
function openMaps() {
  mapDlg.innerHTML = "";
  const box = el("div", { cls: "box" });
  box.append(el("button", { cls: "x", on: { click: () => mapDlg.classList.remove("open") }, "aria-label": "Schließen" }, "✕"), el("h2", {}, "Karten"));
  const cols = el("div", { cls: "cols" });
  // Neue Karte
  const nw = el("div", {}, el("h3", {}, "Neue Karte"));
  const nameIn = el("input", { type: "text", value: "Meine Stadt", "aria-label": "Name der Karte", maxlength: 40 });
  nw.append(el("label", { cls: "row" }, "Name", nameIn));
  const pres = el("div", { cls: "cards" });
  for (const pr of TERRA_PRESETS.slice(1)) pres.append(card(pr.n, "Gelände", presetPreview({ ...pr, seed: newSel.seed }), newSel.preset === pr, () => { newSel.preset = pr; openMaps(); }));
  nw.append(pres);
  nw.append(el("div", { cls: "row" }, "Größe", ...SIZES.map(([v, n]) => el("button", { cls: newSel.size === v ? "on" : "", on: { click: () => { newSel.size = v; openMaps(); } } }, n))));
  nw.append(el("div", { cls: "row" }, `Startwert ${newSel.seed}`, el("button", { on: { click: () => { newSel.seed++; openMaps(); } } }, "Würfeln")));
  const starts = [["leer", "Leeres Land"], ["achsen", "Mit Hauptachsen"], ["beispiel", "Neontal als Vorlage"]];
  nw.append(el("div", { cls: "row" }, ...starts.map(([id, n]) => el("button", { cls: newSel.start === id ? "on" : "", on: { click: () => { newSel.start = id; openMaps(); } } }, n))));
  nw.append(el("button", { cls: "go", on: { click: () => {
    mapDlg.classList.remove("open");
    if (newSel.start === "beispiel") { buildCity(); toast("Neontal geladen: umbauen statt neu anfangen"); }
    else newMap(nameIn.value, newSel.preset, newSel.seed, newSel.start, newSel.size);
  } } }, "Karte anlegen"));
  // Gespeicherte Karten
  const sv = el("div", {}, el("h3", {}, "Gespeicherte Karten"));
  const cur = el("input", { type: "text", value: mapName, "aria-label": "Name beim Speichern", maxlength: 40 });
  sv.append(el("div", { cls: "row" }, cur, el("button", { cls: "go", on: { click: () => { mapName = cur.value || mapName; saveMap(); openMaps(); } } }, "Aktuelle speichern")));
  const list = mapList();
  if (!list.length) sv.append(el("p", { cls: "dim" }, "Noch keine Karte gespeichert."));
  for (const m of list) {
    sv.append(el("div", { cls: "maprow" },
      el("div", {}, el("b", {}, m.name), el("span", { cls: "dim" }, ` · ${m.km} km Straße · ${m.blds} Häuser · ${m.kb} KB · ${new Date(m.date).toLocaleString("de-DE", { dateStyle: "short", timeStyle: "short" })}`)),
      el("button", { on: { click: () => { const d = store("neonpixel.karte." + m.name); if (!d) return toast("Karte nicht gefunden", true); loadMap(JSON.parse(d)); mapDlg.classList.remove("open"); toast(`„${m.name}“ geladen`); } } }, "Laden"),
      el("button", { on: { click: () => { if (!confirm(`Karte „${m.name}“ löschen? Das lässt sich nicht rückgängig machen.`)) return; store("neonpixel.karte." + m.name, null); store(MAP_INDEX, JSON.stringify(mapList().filter((q) => q.name !== m.name))); openMaps(); } } }, "Löschen")));
  }
  sv.append(el("p", { cls: "dim" }, "Im Spiel: eigener Ordner je Karte, Vorschaubild, Teilen als Datei."));
  cols.append(nw, sv); box.append(cols); mapDlg.append(box);
  mapDlg.classList.add("open");
}
mapDlg.addEventListener("click", (e) => { if (e.target === mapDlg) mapDlg.classList.remove("open"); });

// --- Spielbarkeit vor dem Spielen ----------------------------------------------------
function islands() {
  const seen = new Set(); let n = 0, biggest = 0;
  for (const id of nodes.keys()) {
    if (seen.has(id)) continue;
    n++; let size = 0; const q = [id]; seen.add(id);
    while (q.length) { const c = q.pop(); size++; for (const sid2 of nodes.get(c).s) { const s = segs.get(sid2), o = s.a === c ? s.b : s.a; if (!seen.has(o)) { seen.add(o); q.push(o); } } }
    biggest = Math.max(biggest, size);
  }
  return { n, biggest };
}
function playCheck() {
  const isl = islands(), dead = [...nodes.values()].filter((n) => n.s.size === 1).length;
  // Geeicht am heutigen Neontal (≈ 75 %); im Spiel aus gemessenen Draw-Calls und Dreiecken je Kachel.
  const budget = Math.round(((blds.length * 3 + trees.length * 0.5) / 8000) * 100);
  return [
    { ok: segs.size >= 4, t: segs.size >= 4 ? `Straßennetz: ${totalKm().toFixed(1).replace(".", ",")} km` : "Zu wenig Straßen zum Fahren" },
    { ok: isl.n <= 1, warn: true, t: isl.n <= 1 ? "Alles hängt zusammen" : `${isl.n} getrennte Netze (Autos erreichen nicht alles)` },
    { ok: dead < 25, warn: true, t: `${dead} Sackgassen` },
    { ok: blds.length >= 20, t: blds.length >= 20 ? `${blds.length} Gebäude` : "Unter 20 Gebäuden wirkt die Stadt leer" },
    { ok: budget <= 100, t: `Leistungsbudget ${budget} %` + (budget > 100 ? " (zu voll für flüssiges Spielen)" : "") },
    { ok: true, t: "Spielerstart: größte Kreuzung (im Spiel frei wählbar)" },
  ];
}
const chk = el("div", { cls: "hud", id: "check" });
document.body.append(chk);
function openCheck() {
  const res = playCheck(), hard = res.some((r) => !r.ok && !r.warn);
  chk.innerHTML = "";
  chk.append(el("h3", {}, `Spielbereit? · ${mapName}`));
  for (const r of res) chk.append(el("div", { cls: r.ok ? "ok" : r.warn ? "warn" : "bad" }, (r.ok ? "✓ " : r.warn ? "! " : "✕ ") + r.t));
  chk.append(el("div", { cls: "row" },
    el("button", { on: { click: () => chk.classList.remove("open") } }, "Weiterbauen"),
    el("button", { cls: "go", on: { click: () => { chk.classList.remove("open"); if (!S.car) toggleCar(); } } }, hard ? "Trotzdem losfahren" : "▶ Losfahren")));
  chk.classList.add("open");
}
