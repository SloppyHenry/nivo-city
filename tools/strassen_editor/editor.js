// Zustand, Laden/Speichern und Zeichnen des Straßeneditors.
"use strict";

const S = {
  netz: null, klassen: {}, ops: [], angewendet: 0, veraltet: false,
  werkzeug: "auswahl", auswahl: null, hover: null,
  zeichnung: [], enden: [], maus: null, zieh: null,
  ebenen: { gelaende: true, gewaesser: true, landnutzung: true, bezirke: false, weltstrassen: true, orte: true,
    gebiete: true, viertel: true, props: true, spots: true, bestand: true, eigene: true, gruen: true, plaetze: true, gleise: true, wege: true, knoten: true, verstoesse: true },
};
const $ = (id) => document.getElementById(id);
let karte;
let neuZeichnen = false;

function zeichnen() {
  if (!neuZeichnen) { neuZeichnen = true; requestAnimationFrame(render); }
}

function meldung(text, fehler = false) {
  Ux.toast(text, fehler);
}

// ---------- Laden / Speichern ----------

function setzeNetz(doc) {
  S.netz = doc;
  S.klassen = {};
  for (const k of doc.classes) S.klassen[k.name] = k;
  const gleis = (doc.kinds || []).find((k) => k.id === "gleis") || {};
  S.klassen.TRACK = { name: "TRACK", road_width: gleis.width || 4, sidewalk: 0,
    min_curve_radius: gleis.min_curve_radius || 150, corner_radius: 0 };
  S.ops = JSON.parse(JSON.stringify((doc.overrides && doc.overrides.ops) || []));
  S.angewendet = doc.applied_ops || 0;
  S.veraltet = false;
  S.auswahl = null;
  Ux.dirty(false);
  fuelleKlassen();
  if (!karte.geladen) karte.einpassen(doc.half_extent || 460);
  seitenleiste();
  zeichnen();
}

async function laden() {
  for (const url of ["/api/netz", "data/netz.json"]) {
    try {
      const r = await fetch(url, { cache: "no-store" });
      if (r.ok) { setzeNetz(await r.json()); meldung(`Geladen: ${url}`); return; }
    } catch (_) { /* nächster Versuch */ }
  }
  meldung("Keine Stadt geladen. Starte den Editor über Strassen-Editor.command oder lade eine Straßennetz-Datei (Ordner-Symbol unten links).", true);
}

function overridesDok() {
  return { version: 1, ops: S.ops };
}

async function speichern() {
  try {
    const r = await fetch("/api/overrides", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify(overridesDok(), null, 1),
    });
    if (!r.ok) throw new Error(await r.text());
    Ux.dirty(false);
    meldung(`Gespeichert (${S.ops.length} Änderungen)`);
    return true;
  } catch (e) {
    herunterladen();
    meldung("Speichern im Projekt ging nicht – deine Änderungen sind als Datei heruntergeladen. Lege sie nach resources/city/street_plan.overrides.json oder starte den Editor neu.", true);
    return false;
  }
}

async function pruefen() {
  if (!(await speichern())) return undefined;
  meldung("Godot prüft … (~15 s)");
  $("pruefen").disabled = true;
  try {
    const r = await fetch("/api/pruefen", { method: "POST" });
    if (!r.ok) throw new Error(await r.text());
    setzeNetz(await r.json());
    const n = S.netz.report.violations.length;
    meldung(n ? `Geprüft: ${n} ${n === 1 ? "Problem" : "Probleme"} gefunden.` : "Alles baubar – ab auf die Straße! ▶ Spielen", n > 0);
    return n;
  } catch (e) {
    console.error(e);
    meldung("Godot konnte nicht prüfen. Läuft Godot? Nochmal versuchen.", true);
  } finally {
    $("pruefen").disabled = false;
  }
}

// Speichern und das Spiel direkt in der Stadt starten (serve.py startet Godot).
async function spielen() {
  if (!(await speichern())) return;
  if (S.veraltet || S.ops.length > S.angewendet) {
    const n = await pruefen();
    if (n === undefined) return;
    if (n > 0 && !confirm(`Es gibt noch ${n} ${n === 1 ? "Problem" : "Probleme"}. Trotzdem in Godot starten?`)) return;
  }
  try {
    const r = await fetch("/api/spielen", { method: "POST" });
    if (r.status === 404) throw new Error("alt");
    if (!r.ok) throw new Error(await r.text());
    meldung("Godot startet mit deinen Straßen …");
  } catch (e) {
    meldung(e.message === "alt" ? "Der Editor wurde aktualisiert. Bitte das Editor-Fenster (Terminal) schließen und neu starten."
      : "Godot ließ sich nicht starten. Läuft der Editor-Server noch?", true);
  }
}

function herunterladen() {
  const blob = new Blob([JSON.stringify(overridesDok(), null, 1)], { type: "application/json" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = "street_plan.overrides.json";
  a.click();
}

function oeffnen(datei) {
  datei.text().then((t) => { setzeNetz(JSON.parse(t)); Ux.dirty(true, true); meldung(`Geöffnet: ${datei.name}`); });
}

// ---------- Operationen ----------

function opAnhaengen(op) {
  S.ops.push(op);
  Verlauf.merke("strassen", Verlauf.opText(op));
  Ux.dirty(true);
  seitenleiste();
  zeichnen();
}

function rueckgaengig() {
  if (S.zeichnung.length) { S.zeichnung.pop(); S.enden.pop(); zeichnen(); return; }
  if (Bepflanzung.entwurfAbbrechen()) return;
  Verlauf.zurueck();
}

const wiederholen = () => Verlauf.wiederholen();

const offen = () => S.ops.slice(S.angewendet);

// Kanten-Punkte mit Vorschau verschobener Knoten (offene move-Ops).
function kantenPunkte(e) {
  const pts = e.points.map((p) => p.slice());
  for (const op of offen()) {
    if (op.op !== "move") continue;
    for (const i of [0, pts.length - 1]) {
      if (Kurven.dist(pts[i], op.from) <= S.netz.rules.move_tol) pts[i] = op.to.slice();
    }
  }
  if (S.zieh) { // Live-Vorschau beim Ziehen
    if (e.a === S.zieh.i) pts[0] = S.zieh.ziel.slice();
    if (e.b === S.zieh.i) pts[pts.length - 1] = S.zieh.ziel.slice();
  }
  return pts;
}

// ---------- Zeichnen ----------

function render() {
  neuZeichnen = false;
  karte.leeren();
  if (!S.netz) return;
  if (!(karte.skala > 0.05)) karte.einpassen(S.netz.half_extent || 460);
  karte.welt();
  Welt.zeichne(S.ebenen);
  hintergrund();
  const g = S.netz.graph;
  const ersetzt = new Set(offen().filter((o) => o.op === "remove").map((o) => JSON.stringify(o.points)));
  g.edges.forEach((e, i) => {
    const pts = kantenPunkte(e);
    const k = S.klassen[e.class];
    if (istGewaehlt("kante", i)) karte.linie(pts, FARBE.MARKING_WHITE, k.road_width + 2 * k.sidewalk + 4);
    else if (istHover("kante", i)) karte.linie(pts, FARBE.CURB, k.road_width + 2 * k.sidewalk + 4);
    // Kanten mit offener Lösch-/Änderungs-Operation zeigt die Vorschau.
    if (!ersetzt.has(JSON.stringify(e.points))) karte.strasse(pts, k);
  });
  offeneOps();
  if (S.ebenen.knoten) knoten();
  if (S.ebenen.verstoesse) verstoesse();
  Welt.beschriften(S.ebenen);
  Werkzeuge.vorschau();
}

const istGewaehlt = (art, i) => S.auswahl && S.auswahl.art === art && S.auswahl.i === i;
const istHover = (art, i) => S.hover && S.hover.art === art && S.hover.i === i;

function hintergrund() {
  const p = S.netz.plan;
  if (S.ebenen.gebiete) {
    for (const a of p.areas) {
      if (a.polygon.length) karte.polygon(a.polygon, FARBE.FOG);
      else karte.rechteck(a.rect, FARBE.FOG, false);
      karte.text([a.rect[0], a.rect[1]], a.name, FARBE.CURB);
    }
  }
  if (p.canal && p.canal[2] > p.canal[0]) karte.rechteck(p.canal, FARBE.WATER);
  if (S.ebenen.plaetze) {
    for (const pl of p.plazas) {
      const rx = pl.kind === "bw" ? pl.rx : pl.radius;
      const ry = pl.kind === "bw" ? pl.ry : pl.radius;
      karte.ellipse(pl.center, rx, ry, pl.angle_deg, FARBE.FOG);
    }
  }
  if (S.ebenen.wege) for (const r of p.other_roads) karte.linie(r.points, FARBE.SIDEWALK, 1.5, 1);
  if (S.ebenen.gleise) {
    for (const r of p.tracks) karte.linie(r.points, FARBE.MARKING_WHITE, 0, 1, [4, 4]);
  }
}

function offeneOps() {
  for (const op of offen()) {
    if (op.op === "remove") karte.linie(op.points, ROT, 2, 3, [6, 4]);
    else if (op.op === "roundabout") {
      karte.kreis(op.center, op.radius, FARBE.NEON_CYAN, false);
      karte.kreis(op.center, 0, FARBE.NEON_CYAN, true, 3);
    }
    else if (op.op === "add") {
      const k = S.klassen[op.kind === "gleis" ? "TRACK" : op.class];
      karte.strasse(op.points, k, 0.7);
      karte.linie(op.points, FARBE.NEON_CYAN, 0, 1, [3, 3]);
    } else if (op.op === "move") {
      karte.linie([op.from, op.to], FARBE.NEON_CYAN, 0, 1, [3, 3]);
      karte.kreis(op.to, 0, FARBE.NEON_CYAN, true, 4);
    }
  }
}

function knoten() {
  const g = S.netz.graph;
  g.nodes.forEach((n, i) => {
    let farbe = FARBE.CURB;
    if (istGewaehlt("knoten", i)) farbe = FARBE.MARKING_WHITE;
    else if (istHover("knoten", i)) farbe = FARBE.NEON_YELLOW;
    karte.kreis([n[0], n[1]], 0, farbe, true, istHover("knoten", i) ? 5 : 2.5);
  });
}

function verstoesse() {
  for (const v of S.netz.report.violations) {
    karte.kreis([v.x, v.z], 6, ROT, false, 7);
    karte.kreis([v.x, v.z], 9, FARBE.MARKING_WHITE, false, 5);
    karte.text([v.x, v.z - 11], "⚠", ROT);
  }
}

// ---------- Seitenleiste ----------

function fuelleArten() {
  const art = $("art"), typ = $("typ");
  if (!art.options.length) {
    for (const k of S.netz.kinds || [{ id: "strasse", label: "Straße" }]) art.add(new Option(k.label, k.id));
    for (const t of S.netz.street_types || []) typ.add(new Option(t.label, t.id));
    typ.value = "stadt_einspurig";
  }
  typ.style.display = art.value === "strasse" ? "" : "none";
}

// Erlaubte Klassen für Wegeart und Straßentyp.
function erlaubteKlassen() {
  const art = $("art").value;
  if (art !== "strasse") return ((S.netz.kinds || []).find((k) => k.id === art) || {}).classes || [];
  const t = aktuellerTyp();
  return t && t.classes ? t.classes : S.netz.classes.filter((c) => c.in_graph).map((c) => c.name);
}

function aktuellerTyp() {
  return (S.netz.street_types || []).find((t) => t.id === $("typ").value);
}

function fuelleKlassen() {
  fuelleArten();
  const sel = $("klasse");
  const alt = sel.value || "GRID";
  sel.innerHTML = "";
  const namen = erlaubteKlassen();
  for (const k of [...S.netz.classes, S.klassen.TRACK].filter((c) => namen.includes(c.name))) {
    const o = document.createElement("option");
    o.value = k.name;
    o.textContent = Begriffe.klasseText(k);
    o.title = Begriffe.klasseTip(k);
    sel.appendChild(o);
  }
  sel.value = namen.includes(alt) ? alt : namen[0];
}

function seitenleiste() {
  Seite.auswahl();
  Seite.operationen();
  Seite.verstoesse();
  Ux.zustand();
}

window.addEventListener("load", () => {
  karte = new Karte($("karte"));
  Werkzeuge.init();
  Seite.init();
  window.addEventListener("resize", zeichnen);
  laden();
  Welt.laden();
});
