// Kurvenglättung und Vorschau-Regeln des Straßeneditors.
// Maßgeblich bleibt die Godot-Prüfung (StreetChecker); das hier ist nur Vorschau.
"use strict";

const Kurven = (() => {
  const SCHRITT_GRAD = 5; // Winkelschritt der Bögen (StreetRules.CURVE_STEP_DEG)
  const MAX_ANTEIL = 0.5; // Anteil eines Segments, den eine Rundung nutzen darf
  const MIN_KNICK_GRAD = 1; // kleinere Knicke bleiben gerade

  const sub = (a, b) => [a[0] - b[0], a[1] - b[1]];
  const add = (a, b) => [a[0] + b[0], a[1] + b[1]];
  const mul = (a, s) => [a[0] * s, a[1] * s];
  const len = (a) => Math.hypot(a[0], a[1]);
  const norm = (a) => { const l = len(a) || 1; return [a[0] / l, a[1] / l]; };
  const dist = (a, b) => len(sub(a, b));
  const cross = (a, b) => a[0] * b[1] - a[1] * b[0];
  const dot = (a, b) => a[0] * b[0] + a[1] * b[1];

  // Wunschradius einer Klasse: Mindestradius × Bézier-Faktor (wie StreetCurves).
  function wunschRadius(klasse, regeln) {
    return Math.max(klasse.min_curve_radius * regeln.bezier_k, klasse.corner_radius);
  }

  // Glättet die Stützpunkte: jeder Knick wird ein Kreisbogen. Rückgabe:
  // { punkte: [[x,z]...], verstoesse: [{x, z, msg}] } (Radius unter Mindestradius).
  // [radiusWunsch] (m, optional) hebt den Radius über den Klassen-Wunschradius.
  function glaetten(stuetz, klasse, regeln, radiusWunsch = 0) {
    const out = { punkte: [], verstoesse: [], radien: [] };
    if (stuetz.length < 2) { out.punkte = stuetz.slice(); return out; }
    const R = Math.max(wunschRadius(klasse, regeln), radiusWunsch || 0);
    const minR = klasse.min_curve_radius * regeln.curve_tolerance;
    out.punkte.push(stuetz[0]);
    for (let i = 1; i < stuetz.length - 1; i++) {
      const bogen = rundung(stuetz[i - 1], stuetz[i], stuetz[i + 1], R, i, stuetz.length);
      if (!bogen) { out.punkte.push(stuetz[i]); continue; }
      out.punkte.push(...bogen.punkte);
      // Radius kleiner als gewünscht = Stützpunkte zu nah beieinander.
      out.radien.push({ x: stuetz[i][0], z: stuetz[i][1], r: bogen.radius, knapp: bogen.radius < R - 0.5 });
      if (bogen.radius < minR) {
        out.verstoesse.push({
          x: stuetz[i][0], z: stuetz[i][1], regel: "curve_radius",
          msg: `Kurve r=${bogen.radius.toFixed(1)} m < ${klasse.min_curve_radius} m (${klasse.name})`,
        });
      }
    }
    out.punkte.push(stuetz[stuetz.length - 1]);
    return out;
  }

  // Bogen am Knick P zwischen A und C; null bei (fast) gerade.
  function rundung(A, P, C, R, i, n) {
    const d1 = norm(sub(P, A));
    const d2 = norm(sub(C, P));
    const knick = Math.acos(Math.max(-1, Math.min(1, dot(d1, d2))));
    if (knick < (MIN_KNICK_GRAD * Math.PI) / 180) return null;
    const tanHalb = Math.tan(knick / 2);
    // Erste/letzte Strecke darf ganz genutzt werden, innere nur zur Hälfte.
    const lA = dist(A, P) * (i === 1 ? 1 : MAX_ANTEIL);
    const lC = dist(P, C) * (i === n - 2 ? 1 : MAX_ANTEIL);
    const t = Math.min(R * tanHalb, lA, lC);
    const r = t / tanHalb;
    const T1 = sub(P, mul(d1, t));
    const seite = Math.sign(cross(d1, d2));
    const normale = [-d1[1] * seite, d1[0] * seite];
    const M = add(T1, mul(normale, r));
    const start = Math.atan2(T1[1] - M[1], T1[0] - M[0]);
    const schritte = Math.max(1, Math.ceil((knick * 180) / Math.PI / SCHRITT_GRAD));
    const punkte = [];
    for (let k = 0; k <= schritte; k++) {
      const w = start + seite * knick * (k / schritte);
      punkte.push([M[0] + Math.cos(w) * r, M[1] + Math.sin(w) * r]);
    }
    return { punkte, radius: r };
  }

  // Winkel (Grad) zwischen zwei Richtungen.
  function winkel(a, b) {
    const c = dot(norm(a), norm(b));
    return (Math.acos(Math.max(-1, Math.min(1, c))) * 180) / Math.PI;
  }

  // Vorschau-Regeln für eine neue Linie: Armwinkel an angeschlossenen Knoten,
  // lose Enden. [enden] = [{art: "knoten"|"kante"|"frei", richtungen: [[dx,dz]]}].
  function pruefeEnden(punkte, enden, regeln) {
    const v = [];
    if (punkte.length < 2) return v;
    const richtung = [
      sub(punkte[1], punkte[0]),
      sub(punkte[punkte.length - 2], punkte[punkte.length - 1]),
    ];
    const pos = [punkte[0], punkte[punkte.length - 1]];
    for (let k = 0; k < 2; k++) {
      const e = enden[k];
      if (!e || e.art === "frei") {
        v.push({ x: pos[k][0], z: pos[k][1], regel: "loses_ende", warnung: true,
          msg: "Loses Ende: Sackgasse (kurze entfernt der Generator)" });
        continue;
      }
      for (const arm of e.richtungen) {
        const w = winkel(richtung[k], arm);
        if (w < regeln.min_arm_angle_deg) {
          v.push({ x: pos[k][0], z: pos[k][1], regel: "arm_angle",
            msg: `Armwinkel ${w.toFixed(0)}° < ${regeln.min_arm_angle_deg}°` });
        }
      }
    }
    return v;
  }

  // Länge einer Polylinie.
  function laenge(punkte) {
    let s = 0;
    for (let i = 0; i + 1 < punkte.length; i++) s += dist(punkte[i], punkte[i + 1]);
    return s;
  }

  // Nächster Punkt auf einer Polylinie: {p, d, seg}.
  function naechster(p, punkte) {
    let best = { p: punkte[0], d: Infinity, seg: 0 };
    for (let j = 0; j + 1 < punkte.length; j++) {
      const a = punkte[j], ab = sub(punkte[j + 1], a);
      const l2 = dot(ab, ab);
      const t = l2 < 1e-12 ? 0 : Math.max(0, Math.min(1, dot(sub(p, a), ab) / l2));
      const q = add(a, mul(ab, t));
      const d = dist(p, q);
      if (d < best.d) best = { p: q, d, seg: j };
    }
    return best;
  }

  return { glaetten, pruefeEnden, laenge, naechster, dist, sub, winkel, wunschRadius };
})();
