// Knoten ziehen (Werkzeug „Knoten verschieben“ und Auswählen): Straßenende
// verlängern, kürzen, drehen. Magnet: rastet an Knoten und Kanten ein, bis man
// weiter wegzieht (Alt = ohne Magnet). Shift = Richtung im 45°-Raster oder genau
// geradeaus weiter (wie die Winkelhilfen in Cities: Skylines).
"use strict";

const Ziehen = (() => {
  const MAGNET_PX = 18;
  const RASTER_GRAD = 45;

  // Bezugspunkt für Länge und Winkel: Nachbarpunkt auf dem einzigen Arm,
  // sonst die alte Knotenposition.
  function anker(i) {
    const n = S.netz.graph.nodes[i];
    const arme = S.netz.graph.edges.filter((e) => e.a === i || e.b === i);
    if (arme.length !== 1) return { p: [n[0], n[1]], arm: null };
    const e = arme[0];
    const p = e.a === i ? e.points[1] : e.points[e.points.length - 2];
    const weit = e.a === i ? e.points[e.points.length - 1] : e.points[0];
    const q = Kurven.dist(p, n) < 0.5 ? weit : p;
    return { p: q, arm: Kurven.sub(n, q) };
  }

  function start(i, ev) {
    const n = S.netz.graph.nodes[i];
    S.zieh = { i, ziel: [n[0], n[1]], x: ev.clientX, y: ev.clientY, anker: anker(i), magnet: null };
  }

  // Shift: 45°-Raster ab dem Anker, plus „geradeaus weiter“ am Arm.
  function raster(p, a) {
    const d = Kurven.sub(p, a.p);
    const l = Math.hypot(d[0], d[1]);
    const schritt = (RASTER_GRAD * Math.PI) / 180;
    const kandidaten = [Math.round(Math.atan2(d[1], d[0]) / schritt) * schritt];
    if (a.arm) kandidaten.push(Math.atan2(a.arm[1], a.arm[0]));
    const w0 = Math.atan2(d[1], d[0]);
    const abw = (w) => Math.abs(Math.atan2(Math.sin(w - w0), Math.cos(w - w0)));
    const w = kandidaten.reduce((b, k) => (abw(k) < abw(b) ? k : b));
    return [a.p[0] + Math.cos(w) * l, a.p[1] + Math.sin(w) * l];
  }

  // Magnet: nächster fremder Knoten, sonst nächste nicht anliegende Kante.
  function magnet(p, i) {
    const r = MAGNET_PX / karte.skala;
    let best = null;
    S.netz.graph.nodes.forEach((n, k) => {
      const d = Kurven.dist(p, n);
      if (k !== i && d < r && (!best || d < best.d)) best = { p: [n[0], n[1]], d, art: "knoten" };
    });
    if (best) return best;
    S.netz.graph.edges.forEach((e) => {
      if (e.a === i || e.b === i) return;
      const q = Kurven.naechster(p, kantenPunkte(e));
      if (q.d < r && (!best || q.d < best.d)) best = { p: q.p, d: q.d, art: "kante" };
    });
    return best;
  }

  function bewegen(p, ev) {
    const z = S.zieh;
    if (Math.hypot(ev.clientX - z.x, ev.clientY - z.y) <= 4) return;
    let q = ev.shiftKey ? raster(p, z.anker) : p;
    z.magnet = ev.altKey ? null : magnet(q, z.i);
    // Mit Shift nur andocken, wenn der Magnet (fast) auf der Rasterrichtung liegt.
    if (z.magnet && ev.shiftKey && Kurven.dist(z.magnet.p, q) > 2) z.magnet = null;
    z.ziel = z.magnet ? z.magnet.p : q;
  }

  function ende(ev) {
    const z = S.zieh;
    S.zieh = null;
    const n = S.netz.graph.nodes[z.i];
    if (Math.hypot(ev.clientX - z.x, ev.clientY - z.y) <= 4 || Kurven.dist(n, z.ziel) < 0.5) return;
    const r2 = (p) => [Math.round(p[0] * 100) / 100, Math.round(p[1] * 100) / 100];
    opAnhaengen({ op: "move", from: r2(n), to: r2(z.ziel) });
    if (z.magnet) Ux.funke(z.magnet.p);
    meldung(z.magnet ? `Angedockt an ${z.magnet.art === "knoten" ? "Kreuzung" : "Straße"} (ungeprüft)` : "Verschoben (ungeprüft)");
  }

  function vorschau() {
    const z = S.zieh;
    if (!z) return;
    const a = z.anker.p;
    karte.linie([a, z.ziel], FARBE.NEON_YELLOW, 0, 1, [3, 3]);
    karte.kreis(z.ziel, 0, FARBE.NEON_YELLOW, true, 5);
    if (z.magnet) karte.kreis(z.magnet.p, 0, FARBE.NEON_CYAN, false, 12);
    const d = Kurven.sub(z.ziel, a);
    const grad = ((Math.atan2(-d[1], d[0]) * 180) / Math.PI + 360) % 360;
    karte.text(z.ziel, `${Kurven.laenge([a, z.ziel]).toFixed(1)} m · ${grad.toFixed(0)}°`, FARBE.NEON_YELLOW);
  }

  return { start, bewegen, ende, vorschau };
})();
