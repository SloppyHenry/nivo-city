"use strict";
// Bau-Modus Mockup: Dock, Eingabe, Hinweise, Startstadt.

// --- Dock ----------------------------------------------------------------------
function el(tag, attrs = {}, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === "on") for (const [ev, f] of Object.entries(v)) e.addEventListener(ev, f);
    else if (k === "cls") e.className = v;
    else e.setAttribute(k, v);
  }
  for (const k of kids) e.append(k);
  return e;
}
function card(title, sub, visual, on, click) {
  return el("button", { cls: "card" + (on ? " on" : ""), on: { click }, title }, visual, el("b", {}, title), el("span", {}, sub));
}
function imgOf(k) { const i = el("img", { src: thumb(k), alt: "" }); i.loading = "lazy"; return i; }
function crossSection(T) {
  const c = el("canvas", { width: 176, height: 116 }), g = c.getContext("2d"), tot = T.w + 2 * T.sw;
  const sc = 150 / Math.max(tot, 18), x0 = 88 - (tot * sc) / 2, y = 78;
  g.fillStyle = "#0f1517"; g.fillRect(0, y + 8, 176, 40);
  if (T.sw) { g.fillStyle = C.sidewalk; g.fillRect(x0, y - 4, T.sw * sc, 12); g.fillRect(x0 + (T.sw + T.w) * sc, y - 4, T.sw * sc, 12); }
  g.fillStyle = C.asphalt; g.fillRect(x0 + T.sw * sc, y, T.w * sc, 8);
  g.fillStyle = T.col; g.fillRect(x0 + T.sw * sc, y - 1, 2, 9); g.fillRect(x0 + (T.sw + T.w) * sc - 2, y - 1, 2, 9);
  if (T.median) { g.fillStyle = "#16281d"; g.fillRect(88 - sc, y - 3, 2 * sc, 11); }
  g.fillStyle = T.mark === "double" ? C.yellow : C.white;
  if (T.mark !== "none" && !T.median) g.fillRect(87, y, 2, 3);
  if (T.trees) for (const s of [-1, 1]) { const x = 88 + s * (T.w / 2 + T.sw / 2) * sc; g.fillStyle = "#241a14"; g.fillRect(x - 1, y - 22, 3, 20); g.fillStyle = C.leaf2; g.beginPath(); g.arc(x, y - 28, 11, 0, 7); g.fill(); }
  else if (T.sw) for (const s of [-1, 1]) {
    const x = 88 + s * (T.w / 2 + 0.7) * sc; g.fillStyle = C.curb; g.fillRect(x - 1, y - 38, 2, 36);
    const rg = g.createRadialGradient(x, y - 38, 0, x, y - 38, 16); rg.addColorStop(0, rgba(C.lamp, 0.7)); rg.addColorStop(1, rgba(C.lamp, 0));
    g.fillStyle = rg; g.fillRect(x - 16, y - 54, 32, 32);
  }
  g.fillStyle = C.dim || "#a69cc8"; g.font = "12px ui-monospace,monospace"; g.textAlign = "center";
  g.fillText(`${tot} m`, 88, 112);
  return c;
}
function slider(label, min, max, val, on) {
  const i = el("input", { type: "range", min, max, value: val, "aria-label": label });
  i.addEventListener("input", () => on(+i.value));
  return el("label", {}, label, i);
}
function subButtons(list, cur, on) {
  return list.map(([id, txt, key]) => el("button", { cls: id === cur ? "on" : "", on: { click: () => on(id) } }, txt, el("kbd", {}, key)));
}
let bldFilter = -1;
function buildDock() {
  const tabs = $("tabs"); tabs.innerHTML = "";
  for (const t of TOOLS) {
    const ico = el("span", { cls: "ico" }); ico.style.background = t.col;
    tabs.append(el("button", { cls: S.tool === t.id ? "on" : "", role: "tab", "aria-selected": S.tool === t.id, on: { click: () => setTool(t.id) } }, ico, t.n + " ", el("kbd", {}, t.k)));
  }
  const st = $("strip"); st.innerHTML = "";
  const sub = el("div", { cls: "sub" });
  st.append(sub);
  if (S.tool === "road") {
    sub.append(...subButtons([["straight", "Gerade", "1"], ["curve", "Kurve", "2"], ["grid", "Raster", "3"], ["upgrade", "Umbauen", "4"]], S.roadMode, (id) => { S.roadMode = id; cancelRoad(); buildDock(); updateHint(); }));
    const cb = el("input", { type: "checkbox" }); cb.checked = S.autoGrow; cb.addEventListener("change", () => (S.autoGrow = cb.checked));
    sub.append(el("label", {}, "Häuser wachsen", cb));
    if (S.roadMode === "grid") sub.append(slider(`Block ${S.gridStep} m`, 40, 120, S.gridStep, (v) => { S.gridStep = Math.round(v / 8) * 8; sub.querySelector("label:last-child").firstChild.textContent = `Block ${S.gridStep} m`; }));
    for (const [id, T] of Object.entries(TYPES)) st.append(card(T.name, T.info, crossSection(T), S.roadType === id, () => { S.roadType = id; buildDock(); }));
  } else if (S.tool === "zone") {
    sub.append(slider("Pinsel", 20, 160, S.brush, (v) => (S.brush = v)));
    sub.append(el("button", { on: { click: () => toast("Maus über einen Block, dann N drücken") } }, "Neu würfeln", el("kbd", {}, "N")));
    ZONES.forEach((z, i) => {
      if (!z) return;
      const sw = el("div", { cls: "sw" }); sw.style.background = rgba(z.col, 0.18); sw.style.border = `1px solid ${z.col}`;
      const ks = i === 5 ? [TREES[0].k, TREES[4].k] : CAT.filter((m) => m.z === i).slice(0, 2).map((m) => m.k);
      ks.forEach((k) => sw.append(imgOf(k)));
      st.append(card(z.name, `Taste ${i}`, sw, S.zone === i, () => { S.zone = i; buildDock(); }));
    });
    const sw0 = el("div", { cls: "sw" }); sw0.style.border = "1px dashed #3a2a60";
    st.append(card("Leeren", "Taste 0", sw0, S.zone === 0, () => { S.zone = 0; buildDock(); }));
  } else if (S.tool === "bld") {
    const f = [[-1, "Alle"], [1, "Türme"], [2, "Altstadt"], [3, "Werk"], [4, "Bahnhof"], [0, "Besondere"]];
    sub.append(...f.map(([z, n]) => el("button", { cls: bldFilter === z ? "on" : "", on: { click: () => { bldFilter = z; buildDock(); } } }, n)));
    for (const m of CAT.filter((m) => bldFilter < 0 || m.z === bldFilter)) st.append(card(m.n, `${m.w}×${m.d} m · ${m.h} m`, imgOf(m.k), S.bld === m, () => { S.bld = m; buildDock(); }));
  } else if (S.tool === "green") {
    greenStrip(st, sub);
  } else if (S.tool === "terrain") {
    terrainStrip(st, sub);
  } else {
    sub.append(el("label", {}, "Klick oder ziehen"));
    st.append(el("div", { cls: "note" }, el("b", {}, "Abriss: "), "Straße, Haus oder Baum unter der Maus leuchtet rot. Klick entfernt, Ziehen räumt alles auf dem Weg. Cmd+Z holt es zurück."));
  }
}
function setTool(id) { S.tool = id; cancelRoad(); S.hover = null; if (id === "green" && S.brush > 80) S.brush = 24; buildDock(); updateHint(); }

// --- Hinweise, Tooltip, Info, Status ---------------------------------------------
const HINTS = {
  straight: "<b>Gerade:</b> Klick Start · Klick Ende (verkettet) · <kbd>Esc</kbd>/Rechtsklick beendet · <kbd>Shift</kbd> 15°-Raster · rastet an Kreuzungen, Straßen und Hilfslinien",
  curve: "<b>Kurve:</b> Klick Start · Klick Richtung · Klick Ende. Die nächste Kurve geht tangential weiter.",
  grid: "<b>Raster:</b> Rechteck aufziehen, Blockgröße links einstellen. Loslassen baut alle Straßen samt Kreuzungen.",
  upgrade: "<b>Umbauen:</b> Straßentyp unten wählen, dann eine Straße anklicken.",
  zone: "<b>Viertel malen:</b> Ziehen färbt, Loslassen lässt Häuser an den Straßen wachsen. <kbd>N</kbd> würfelt den Block unter der Maus neu.",
  bld: "<b>Gebäude:</b> rastet an der nächsten Straße ein und schaut zu ihr. <kbd>E</kbd> dreht · <kbd>Alt</kbd> frei setzen.",
  single: "<b>Grün einzeln:</b> Klick setzt eine Pflanze aus deiner Auswahl (Vielfalt würfelt Art und Größe).",
  brush: "<b>Grün-Pinsel:</b> Ziehen füllt bis zur eingestellten Dichte auf, nie dichter. Shift+Klick auf Karten mischt Arten. <kbd>Shift</kbd>+Ziehen entfernt.",
  erase: "<b>Grün entfernen:</b> Ziehen räumt alle Pflanzen im Kreis.",
  terrain: "<b>Gelände:</b> Ziehen formt. <kbd>1</kbd> Heben · <kbd>2</kbd> Senken · <kbd>3</kbd> Glätten · <kbd>4</kbd> Ebnen · <kbd>5</kbd> Generator",
  gen: "<b>Gelände-Generator:</b> Vorlage wählen, Regler schieben, <kbd>N</kbd> würfelt. Straßen bleiben und ebnen sich neu, Häuser im Wasser verschwinden.",
  bulldoze: "<b>Abriss:</b> Klick oder ziehen. Rot = wird entfernt.",
};
function updateHint() {
  const key = S.tool === "road" ? S.roadMode : S.tool === "green" ? S.gMode : S.tool === "terrain" && S.terra === "gen" ? "gen" : S.tool;
  $("hint").innerHTML = HINTS[key] +
    " &nbsp;·&nbsp; <span style='opacity:.8'>Rad zoomt · Rechts ziehen/WASD schiebt · <kbd>Tab</kbd> Plan · <kbd>F</kbd> Probefahrt</span>";
}
let toastTimer = 0;
function toast(msg, bad) {
  const t = $("toast"); t.textContent = msg; t.style.display = "block"; t.style.borderColor = bad ? C.red : C.cyan;
  clearTimeout(toastTimer); toastTimer = setTimeout(() => (t.style.display = "none"), 2600);
}
const fmt = (v) => Math.round(v).toLocaleString("de-DE");
function tipLines() {
  const g = S.ghost, out = [];
  const vic = (v) => { if (v && v.blds.length) out.push(`<span class="warn">${v.blds.length} ${v.blds.length === 1 ? "Haus weicht" : "Häuser weichen"}</span>`); };
  if (S.tool === "road") {
    if (!g) { if (S.roadMode !== "grid" && S.roadMode !== "upgrade") out.push(S.snap ? `<span class="ok">● ${S.snap.kind === "node" ? "Kreuzung" : "an Straße"}</span>` : `<span class="dim">Klick = Start</span>`); return out; }
    if (g.kind === "dir") return [`<span class="dim">Richtung wählen</span>`];
    if (g.kind === "upgrade") { out.push(`${TYPES[g.seg.type].name} → <b>${TYPES[g.type].name}</b>`); vic(g.vic); return out; }
    if (g.kind === "grid") { if (g.nx) out.push(`Raster ${g.nx}×${g.ny} · ${fmt(g.w)}×${fmt(g.h)} m`); vic(g.vic); return out; }
    out.push(`<b>${TYPES[g.type].name}</b> · ${fmt(g.len)} m`);
    if (g.bad) { out.push(`<span class="bad">✕ ${g.bad}</span>`); return out; }
    if (g.C) out.push(`Kurve R ${g.R === Infinity ? "∞" : fmt(g.R)} m`);
    out.push(`<span class="${g.grade > 8 ? "warn" : "dim"}">Steigung ${g.grade.toFixed(1)} %</span>`);
    if (g.cross) out.push(`<span class="ok">+${g.cross} ${g.cross === 1 ? "Kreuzung" : "Kreuzungen"}</span>`);
    if (g.water) out.push(`<span class="ok">Brücke ${fmt(g.water)} m</span>`);
    if (S.snap) out.push(`<span class="ok">● ${S.snap.kind === "node" ? "an Kreuzung" : "an Straße"}</span>`);
    vic(g.vic);
  } else if (S.tool === "bld" && g) out.push(`<b>${S.bld.n}</b>`, g.ok ? `<span class="ok">passt</span>` : `<span class="bad">kein Platz</span>`);
  else if (S.tool === "bulldoze" && S.hover) out.push(`<span class="bad">Abreißen: ${S.hover.kind === "bld" ? S.hover.o.m.n : S.hover.kind === "tree" ? "Baum" : TYPES[S.hover.o.type].name}</span>`);
  else if (S.tool === "zone") out.push(`<b>${S.zone ? ZONES[S.zone].name : "Leeren"}</b>`);
  else if (S.tool === "terrain" && S.terra !== "gen") out.push(`Boden ${hAt(S.mouse.x, S.mouse.y).toFixed(1)} m`);
  else if (S.tool === "green" && g && g.kind === "plant") out.push(`<b>${g.p.t.n}</b> · ${g.p.h.toFixed(1)} m`, g.ok ? `<span class="ok">passt</span>` : `<span class="bad">kein Platz</span>`);
  else if (S.tool === "green" && S.gMode === "brush") out.push(`<span class="dim">${densityText()}</span>`);
  return out;
}
function updateTip() {
  const lines = tipLines(), t = $("tip");
  if (!lines.length || S.pan || (!S.mouse.sx && !S.mouse.sy)) { t.style.display = "none"; return; }
  t.innerHTML = lines.join("<br>"); t.style.display = "block";
  const x = Math.min(S.mouse.sx + 18, cw - t.offsetWidth - 8), y = Math.min(S.mouse.sy + 20, ch - t.offsetHeight - 170);
  t.style.left = x + "px"; t.style.top = y + "px";
}
let infoKey = null;
function updateInfo() {
  const box = $("info"), drawing = S.A || S.gridFrom || S.tool === "bld";
  const h = drawing ? null : pick(S.mouse.x, S.mouse.y);
  const o = h && (h.kind === "bld" || (h.kind === "tree" && h.o.t && h.o.t.k)) ? h.o : null;
  if (o === infoKey) return;
  infoKey = o;
  if (!o) { box.style.display = "none"; return; }
  if (!o.m) {
    const [g2, m2] = o.t.k.split("__");
    box.innerHTML = `<img src="${thumb(o.t.k)}" alt=""><h3>${o.t.n}</h3><p><code>assets/models/${g2}/${m2}.glb</code></p><p>${o.h.toFixed(1)} m hoch</p>`;
    box.style.display = "block"; return;
  }
  const [grp, mdl] = o.m.k.split("__");
  box.innerHTML = `<img src="${thumb(o.m.k)}" alt=""><h3>${o.m.n}</h3><p><code>assets/models/${grp}/${mdl}.glb</code></p>` +
    `<p>${o.m.z ? ZONES[o.m.z].name : "Besonderes Gebäude"}</p><p>${o.m.w}×${o.m.d} m · ${Math.round(o.h)} m hoch</p>` +
    `<p style="clear:both;margin-top:6px;opacity:.8">Im Spiel stünde hier genau dieses Modell; im Mockup ein Klotz in seiner Größe.</p>`;
  box.style.display = "block";
}
function updateStatus() {
  let km = 0, cross = 0;
  for (const s of segs.values()) km += s.len;
  for (const n of nodes.values()) if (n.s.size >= 3) cross++;
  $("status").innerHTML = `Straßen <b>${(km / 1000).toFixed(1).replace(".", ",")} km</b> · Kreuzungen <b>${cross}</b> · Gebäude <b>${fmt(blds.length)}</b> · Bäume <b>${fmt(trees.length)}</b>` +
    ` · Boden <b>${hAt(S.mouse.x, S.mouse.y).toFixed(1).replace(".", ",")} m</b> · Zoom <b>${view.z.toFixed(2)}</b> px/m · <b>${Math.round(fps)}</b> fps`;
  $("undo").disabled = !past.length; $("redo").disabled = !future.length;
}
function updateTool(shift, alt) {
  if (S.tool === "road") roadGhost(shift);
  else if (S.tool === "bld") bldGhost(alt);
  else if (S.tool === "green") plantGhost();
  else { S.ghost = null; S.snap = null; }
  if (S.tool === "bulldoze") S.hover = pick(S.mouse.x, S.mouse.y);
  updateTip(); updateInfo();
}

// --- Eingabe -----------------------------------------------------------------------
function setMouse(e) { S.mouse.sx = e.offsetX; S.mouse.sy = e.offsetY; const w = toWorld(e.offsetX, e.offsetY); S.mouse.x = w.x; S.mouse.y = w.y; }
cv.addEventListener("pointerdown", (e) => {
  cv.setPointerCapture(e.pointerId); setMouse(e);
  if (e.button === 1 || e.button === 2 || (e.button === 0 && S.keys.has(" "))) { S.pan = { sx: e.clientX, sy: e.clientY, vx: view.x, vy: view.y, btn: e.button, moved: false }; return; }
  if (e.button !== 0) return;
  S.down = true; S.bulldozed = false;
  updateTool(e.shiftKey, e.altKey);
  const m = S.mouse;
  if (S.tool === "road") { if (S.roadMode === "grid") S.gridFrom = { x: m.x, y: m.y }; else roadClick(); }
  else if (S.tool === "zone") { commit(); paintZone(); }
  else if (S.tool === "bld") {
    const g = S.ghost;
    if (g && g.ok) { commit(); blds.push({ ...g.b, seed: Math.floor(Math.random() * 1e9), born: now() }); poof(g.b.x, g.b.y, C.cyan); }
    else toast("Hier ist kein Platz: Straße, Wasser, Hang oder Nachbarhaus im Weg.", true);
  } else if (S.tool === "green") plantClick();
  else if (S.tool === "terrain" && S.terra !== "gen") { commit(); S.flatH = hAt(m.x, m.y); }
  else if (S.tool === "bulldoze") { S.hover = pick(m.x, m.y); bulldoze(); }
  updateTool(e.shiftKey, e.altKey);
});
cv.addEventListener("pointermove", (e) => {
  setMouse(e);
  if (S.pan) {
    const dx = e.clientX - S.pan.sx, dy = e.clientY - S.pan.sy;
    if (Math.hypot(dx, dy) > 4) S.pan.moved = true;
    view.x = S.pan.vx - dx / view.z; view.y = S.pan.vy - dy / view.z; S.follow = false;
    return;
  }
  if (S.down && S.tool === "zone") paintZone();
  updateTool(e.shiftKey, e.altKey);
  if (S.down && S.tool === "bulldoze" && S.hover) bulldoze();
});
cv.addEventListener("pointerup", (e) => {
  if (S.pan) { if (S.pan.btn === 2 && !S.pan.moved) { cancelRoad(); updateTool(); } S.pan = null; return; }
  if (!S.down) return;
  S.down = false;
  if (S.tool === "road" && S.roadMode === "grid") gridRelease();
  if (S.tool === "zone") zoneRelease();
  if (S.tool === "terrain" && S.terra !== "gen") { const wet = blds.filter((b) => corners(b).some((p) => hAt(p.x, p.y) < 0)); wet.forEach((b) => poof(b.x, b.y, C.spark)); const w = new Set(wet); blds = blds.filter((b) => !w.has(b)); }
  updateTool(e.shiftKey, e.altKey);
});
cv.addEventListener("contextmenu", (e) => e.preventDefault());
cv.addEventListener("wheel", (e) => {
  e.preventDefault();
  const before = toWorld(e.offsetX, e.offsetY);
  view.z = clamp(view.z * Math.exp(-e.deltaY * 0.0015), 0.3, 14);
  const after = toWorld(e.offsetX, e.offsetY);
  view.x += before.x - after.x; view.y += before.y - after.y;
  setMouse(e); updateTool(e.shiftKey, e.altKey);
}, { passive: false });

const TOOL_KEYS = { r: "road", z: "zone", g: "bld", p: "green", t: "terrain", b: "bulldoze" };
function setView(mode) { view.mode = mode; $("vNeon").classList.toggle("on", mode === "neon"); $("vPlan").classList.toggle("on", mode === "plan"); }
function toggleKonzept(open) { $("konzept").classList.toggle("open", open ?? !$("konzept").classList.contains("open")); }
window.addEventListener("keydown", (e) => {
  if (e.target.tagName === "INPUT" && e.key !== "Escape") return;
  const k = e.key.length === 1 ? e.key.toLowerCase() : e.key;
  S.keys.add(k);
  if ((e.metaKey || e.ctrlKey) && k === "z") { e.preventDefault(); if (e.shiftKey ? redo() : undo()) toast(e.shiftKey ? "Wiederholt" : "Rückgängig"); cancelRoad(); return; }
  if (e.metaKey || e.ctrlKey || e.altKey && k !== "Alt") return;
  if (k === "Escape") {
    const open = ["konzept", "karten", "check"].find((id) => $(id) && $(id).classList.contains("open"));
    if (open) $(open).classList.remove("open"); else cancelRoad();
  }
  else if (k === "Tab") { e.preventDefault(); setView(view.mode === "neon" ? "plan" : "neon"); }
  else if (k === "k") toggleKonzept();
  else if (k === "m") openMaps();
  else if (k === "f") toggleCar();
  else if (k === "v") { view.zones = !view.zones; $("vZone").classList.toggle("on", view.zones); }
  else if (k === "h") { view.contours = !view.contours; $("vHoehe").classList.toggle("on", view.contours); }
  else if (k === "n" && S.tool === "terrain" && S.terra === "gen") { terraChange(() => gen.seed++, true); buildDock(); toast(`Neu gewürfelt (Startwert ${gen.seed})`); }
  else if (k === "n") rerollAt();
  else if (k === "Enter") cancelRoad();
  else if ((k === "e" || k === "q") && S.tool === "bld") S.rot += (k === "e" ? 1 : -1) * Math.PI / 2;
  else if (TOOL_KEYS[k] && !(k === "z" && S.tool === "zone" && false)) setTool(TOOL_KEYS[k]);
  else if (k === "[" || k === "]") {
    if (S.tool === "road") { const ids = Object.keys(TYPES), i = ids.indexOf(S.roadType); S.roadType = ids[(i + (k === "]" ? 1 : ids.length - 1)) % ids.length]; buildDock(); }
    else { S.brush = clamp(S.brush * (k === "]" ? 1.25 : 0.8), 8, 200); }
  } else if (/^[0-9]$/.test(k)) {
    const n = +k;
    if (S.tool === "road" && n >= 1 && n <= 4) { S.roadMode = ["straight", "curve", "grid", "upgrade"][n - 1]; cancelRoad(); buildDock(); updateHint(); }
    else if (S.tool === "zone" && n <= 5) { S.zone = n; buildDock(); }
    else if (S.tool === "terrain" && n >= 1 && n <= 5) { S.terra = ["raise", "lower", "smooth", "flat", "gen"][n - 1]; gen.dirty = false; buildDock(); updateHint(); }
    else if (S.tool === "green" && n >= 1 && n <= 3) { S.gMode = ["single", "brush", "erase"][n - 1]; S.ghost = null; buildDock(); updateHint(); }
  }
  updateTool(e.shiftKey, e.altKey);
});
window.addEventListener("keyup", (e) => { S.keys.delete(e.key.length === 1 ? e.key.toLowerCase() : e.key); if (e.key === "Shift") S.keys.delete("Shift"); });
window.addEventListener("blur", () => S.keys.clear());
window.addEventListener("resize", resize);
window.addEventListener("beforeunload", () => {});
$("undo").onclick = () => { if (undo()) toast("Rückgängig"); cancelRoad(); };
$("redo").onclick = () => { if (redo()) toast("Wiederholt"); cancelRoad(); };
$("vNeon").onclick = () => setView("neon");
$("vPlan").onclick = () => setView("plan");
$("vZone").onclick = () => { view.zones = !view.zones; $("vZone").classList.toggle("on", view.zones); };
$("vHoehe").onclick = () => { view.contours = !view.contours; $("vHoehe").classList.toggle("on", view.contours); };
$("konzeptBtn").onclick = () => toggleKonzept(true);
$("konzeptZu").onclick = () => toggleKonzept(false);
$("konzept").addEventListener("click", (e) => { if (e.target.id === "konzept") toggleKonzept(false); });
$("probe").onclick = () => toggleCar();
$("play").onclick = () => openCheck();
$("karteBtn").onclick = () => openMaps();

// --- Startstadt ----------------------------------------------------------------------
function cityRoad(type, a, b, c) {
  placeRoad(type, snapAt(a[0], a[1], 3) || { x: a[0], y: a[1] }, snapAt(b[0], b[1], 3) || { x: b[0], y: b[1] }, c ? { x: c[0], y: c[1] } : null);
}
function buildCity() {
  genTerrain(); genZones();
  cityRoad("boulevard", [40, 556], [1160, 556]);
  cityRoad("boulevard", [612, 120], [612, 1135]);
  for (const x of [900, 1000, 1100]) cityRoad("stadt", [x, 400], [x, 900]);
  for (const y of [450, 760, 900]) cityRoad("stadt", [860, y], [1150, y]);
  cityRoad("allee", [420, 300], [804, 300]);
  for (const x of [420, 484, 548, 676, 740, 804]) cityRoad("stadt", [x, 300], [x, 960]);
  for (const y of [364, 428, 492, 684, 748, 860, 960]) cityRoad("stadt", [420, y], [804, y]);
  cityRoad("stadt", [804, 620], [1150, 620]);
  cityRoad("stadt", [420, 620], [804, 620]);
  cityRoad("stadt", [60, 364], [420, 364]);
  cityRoad("stadt", [60, 748], [420, 748]);
  cityRoad("allee", [804, 300], [1000, 400], [930, 270]);
  const A = { x: 190, y: 120 }, Cc = { x: 200, y: 580 }, B = { x: 270, y: 1050 }, bank = (t) => { const p = qpt(A, Cc, B, t); return [p.x, p.y]; };
  cityRoad("stadt", [A.x, A.y], [B.x, B.y], [Cc.x, Cc.y]);
  cityRoad("gasse", [50, 280], bank(0.2), [140, 250]);
  cityRoad("gasse", [40, 470], bank(0.42), [120, 520]);
  cityRoad("gasse", [70, 640], [150, 830], [60, 770]);
  cityRoad("gasse", [150, 830], bank(0.84), [210, 890]);
  cityRoad("gasse", [880, 170], [1130, 250], [1010, 50]);
  cityRoad("gasse", [880, 170], [1130, 250], [1000, 320]);
  cityRoad("schnell", [30, 1090], [1170, 1010], [600, 1190]);
  for (const s of segs.values()) conformTerrain(s);
  for (const s of segs.values()) fillSeg(s, 0);
  scatterTrees(1010, 170, 175, 240, TREES);
  scatterTrees(160, 1000, 90, 40, TREES.slice(0, 3));
  for (const o of [...blds, ...trees]) o.born = 0;
  past.length = 0; future.length = 0;
}

resize();
buildCity();
view.z = clamp(Math.min(cw, ch) / 1050, 0.3, 2); view.x = 600; view.y = 640;
buildDock(); updateHint();
setInterval(updateStatus, 250);
requestAnimationFrame(frame);
setTimeout(() => toast("Mockup: Straße ziehen (R), Viertel malen (Z), neue Karte (M), Probefahrt (F). K erklärt das Konzept."), 400);
