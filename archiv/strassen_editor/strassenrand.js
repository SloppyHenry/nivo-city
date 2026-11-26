// Straßenrand: Straßenmöbel (Bank, Laterne, Mülleimer, Hydrant, …) und Licht & Schilder rasten auf dem
// Gehweg der nächsten Straße ein und schauen zur Fahrbahn; Ampeln nur an Kreuzungen. Auf die
// Fahrbahn lässt sich nichts setzen, auch keine Pflanze. Alt = frei setzen (nur neben der Fahrbahn).
"use strict";

const Strassenrand = (() => {
  // Einrasten bis so weit (m) über die Hauskante des Gehwegs hinaus.
  const REICHWEITE = 8;
  // Ampel: höchstens so weit (m) vom Kreuzungsmittelpunkt.
  const KREUZUNG = 18;
  // Abstand zum Bordstein als Anteil der Gehwegbreite (0 = Bordstein, 1 = Hauskante).
  const LAGE = {
    laterne: 0.15, doppellaterne: 0.15, ampel: 0.15, hydrant: 0.15, poller: 0.05, muelleimer: 0.3,
    parkbank: 0.75, fahrradstaender: 0.6, litfasssaeule: 0.5, telefonzelle: 0.8, bushaltestelle: 0.7,
    schild: 0.9,
  };
  const NAME = { laterne_alt: "laterne" };
  let alt = false;

  // "strasse/laterne_alt" -> "laterne"; Marker-Typen ("ampel") bleiben.
  const art = (key) => { const n = String(key).split("/").pop(); return NAME[n] || n; };
  const istMoebel = (key) => LAGE[art(key)] !== undefined;
  const kanten = () => (S.netz ? S.netz.graph.edges : []);
  const halb = (e) => (S.klassen[e.class] ? S.klassen[e.class].road_width / 2 : 0);

  // Liegt p auf einer Fahrbahn (mit [rand] m Zugabe)?
  function aufFahrbahn(p, rand = 0.3) {
    return kanten().some((e) => halb(e) > 0 && Kurven.naechster(p, kantenPunkte(e)).d < halb(e) + rand);
  }

  // Nächste Straße: {e, n (Fußpunkt, seg), pts, kante = Abstand zur Hauskante}.
  function naechste(p) {
    let best = null;
    for (const e of kanten()) {
      const k = S.klassen[e.class];
      if (!k || !k.road_width) continue;
      const pts = kantenPunkte(e);
      const n = Kurven.naechster(p, pts);
      const kante = n.d - k.road_width / 2 - k.sidewalk;
      if (!best || kante < best.kante) best = { e, k, n, pts, kante };
    }
    return best;
  }

  function kreuzungNah(p) {
    if (!S.netz) return false;
    const grad = new Map();
    for (const e of kanten()) for (const i of [e.a, e.b]) grad.set(i, (grad.get(i) || 0) + 1);
    return S.netz.graph.nodes.some((q, i) => grad.get(i) >= 3 && Kurven.dist(p, q) < KREUZUNG);
  }

  // Position für [key] bei p: {p, rot (Grad oder null), ok, grund}.
  function einrasten(p, key) {
    const frei = { p, rot: null, ok: !aufFahrbahn(p), grund: "Nicht auf die Fahrbahn" };
    if (!istMoebel(key) || alt || !S.netz) return frei;
    const s = naechste(p);
    if (!s || s.kante > REICHWEITE) {
      return art(key) === "ampel" ? { ...frei, ok: false, grund: "Ampeln stehen nur an Kreuzungen" } : frei;
    }
    const a = s.pts[s.n.seg], b = s.pts[s.n.seg + 1];
    const l = Kurven.dist(a, b) || 1;
    const nrm = [-(b[1] - a[1]) / l, (b[0] - a[0]) / l];
    const seite = (p[0] - s.n.p[0]) * nrm[0] + (p[1] - s.n.p[1]) * nrm[1] < 0 ? -1 : 1;
    const weg = s.k.road_width / 2 + Math.max(s.k.sidewalk, 1.5) * LAGE[art(key)] + 0.3;
    const q = [s.n.p[0] + nrm[0] * seite * weg, s.n.p[1] + nrm[1] * seite * weg];
    const rot = (Math.atan2(-nrm[1] * seite, -nrm[0] * seite) * 180) / Math.PI;
    const r = { p: q, rot, ok: true, grund: "" };
    if (aufFahrbahn(q, 0.2)) return { ...r, ok: false, grund: "Ecke: läge auf der Fahrbahn der Querstraße" };
    if (art(key) === "ampel" && !kreuzungNah(q)) return { ...r, ok: false, grund: "Ampeln stehen nur an Kreuzungen" };
    return r;
  }

  window.addEventListener("keydown", (ev) => { if (ev.key === "Alt") alt = true; }, true);
  window.addEventListener("keyup", (ev) => { if (ev.key === "Alt") alt = false; }, true);
  window.addEventListener("blur", () => { alt = false; });
  return { einrasten, aufFahrbahn, istMoebel };
})();
