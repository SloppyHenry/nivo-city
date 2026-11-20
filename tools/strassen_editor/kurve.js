// Kurven-Werkzeug (wie Cities: Skylines): Start, Richtung, Ende -> ein
// gleichmäßiger Kreisbogen, tangential am Start. Kette: nach dem Ende geht es
// tangential weiter, bis Esc. Radius-Feld gesetzt = fester Radius.
"use strict";

const Kurve = (() => {
  const SCHRITT = (3 * Math.PI) / 180;
  let start = null; // {p, t (Einheitsrichtung oder null)}

  const norm = (a) => { const l = Math.hypot(a[0], a[1]) || 1; return [a[0] / l, a[1] / l]; };
  const cross = (a, b) => a[0] * b[1] - a[1] * b[0];

  function abbrechen() { start = null; zeichnen(); }

  // Richtung an einem Straßenende (genau ein Arm): geradeaus weiter.
  function tangenteVon(f) {
    if (f.art !== "knoten" || f.richtungen.length !== 1) return null;
    const a = f.richtungen[0];
    return norm([-a[0], -a[1]]);
  }

  // Bogen ab S mit Tangente t zum Ziel E. Mit festem Radius R liegt das Ende
  // auf dem Kreis, nächst zur Maus. Rückgabe {punkte, radius, ende, tEnde}.
  function bogen(S, t, E, Rfest) {
    const n = [-t[1], t[0]]; // links
    const c = Kurven.sub(E, S);
    let r;
    if (Rfest) r = Math.sign(cross(t, c) || 1) * Rfest;
    else {
      const k = cross(t, c);
      if (Math.abs(k) < 1e-6 * Math.hypot(c[0], c[1]) ** 2) return gerade(S, t, E);
      r = (c[0] * c[0] + c[1] * c[1]) / (2 * k);
    }
    const M = [S[0] + n[0] * r, S[1] + n[1] * r];
    const R = Math.abs(r);
    const a0 = Math.atan2(S[1] - M[1], S[0] - M[0]);
    const zielW = Math.atan2(E[1] - M[1], E[0] - M[0]);
    let sweep = zielW - a0;
    if (r > 0) { while (sweep <= 0) sweep += 2 * Math.PI; } else { while (sweep >= 0) sweep -= 2 * Math.PI; }
    const schritte = Math.max(2, Math.ceil(Math.abs(sweep) / SCHRITT));
    const punkte = [];
    for (let i = 0; i <= schritte; i++) {
      const w = a0 + (sweep * i) / schritte;
      punkte.push([M[0] + Math.cos(w) * R, M[1] + Math.sin(w) * R]);
    }
    const we = a0 + sweep;
    const tEnde = r > 0 ? [-Math.sin(we), Math.cos(we)] : [Math.sin(we), -Math.cos(we)];
    return { punkte, radius: R, ende: punkte[punkte.length - 1], tEnde };
  }

  function gerade(S, t, E) {
    const l = Math.max(0, (E[0] - S[0]) * t[0] + (E[1] - S[1]) * t[1]);
    const ende = [S[0] + t[0] * l, S[1] + t[1] * l];
    return { punkte: [S, ende], radius: Infinity, ende, tEnde: t };
  }

  // Aktueller Entwurf zur Maus (Ende rastet ein, außer bei festem Radius).
  function entwurf(maus) {
    if (!start || !start.t) return null;
    const Rfest = +$("radius").value || 0;
    const f = Rfest ? { p: maus, art: "frei" } : Werkzeuge.fang(maus);
    return { ...bogen(start.p, start.t, f.p, Rfest), fang: f };
  }

  function klick(p) {
    if (!start) {
      const f = Werkzeuge.fang(p);
      start = { p: f.p, t: tangenteVon(f) };
    } else if (!start.t) {
      if (Kurven.dist(start.p, p) > 0.5) start.t = norm(Kurven.sub(p, start.p));
    } else {
      const e = entwurf(p);
      if (!e || Kurven.laenge(e.punkte) < 1) return;
      Werkzeuge.neueStrasse(e.punkte);
      const r = isFinite(e.radius) ? `r=${Math.round(e.radius)} m` : "gerade";
      meldung(`Kurve angelegt (${Math.round(Kurven.laenge(e.punkte))} m, ${r})`, zuEng(e));
      // Kette: am Ende tangential weiter, außer es dockt an Bestehendes an.
      if (e.fang.art !== "frei") Ux.funke(e.fang.p);
      start = e.fang.art === "frei" ? { p: e.ende, t: e.tEnde } : null;
    }
    zeichnen();
  }

  function zuEng(e) {
    const k = Werkzeuge.klasse();
    return e.radius < k.min_curve_radius * S.netz.rules.curve_tolerance;
  }

  function vorschau() {
    if (!S.maus) return;
    if (!start) { karte.kreis(Werkzeuge.fang(S.maus).p, 0, FARBE.NEON_CYAN, false, 6); return; }
    karte.kreis(start.p, 0, FARBE.NEON_CYAN, true, 4);
    if (!start.t) {
      karte.linie([start.p, S.maus], FARBE.NEON_CYAN, 0, 1, [4, 4]);
      karte.text(S.maus, "Richtung klicken", FARBE.NEON_CYAN);
      return;
    }
    const e = entwurf(S.maus);
    karte.linie([start.p, [start.p[0] + start.t[0] * 30, start.p[1] + start.t[1] * 30]], FARBE.CURB, 0, 1, [3, 3]);
    karte.strasse(e.punkte, Werkzeuge.klasse(), 0.85);
    const farbe = zuEng(e) ? ROT : FARBE.NEON_CYAN;
    karte.linie(e.punkte, farbe, 0, 2);
    if (e.fang.art !== "frei") karte.kreis(e.fang.p, 0, FARBE.NEON_CYAN, false, 10);
    const r = isFinite(e.radius) ? `r ${Math.round(e.radius)} m` : "gerade";
    const min = Werkzeuge.klasse().min_curve_radius;
    const l = Kurven.laenge(e.punkte);
    const grad = isFinite(e.radius) ? ` · ${Math.round((l / e.radius) * 180 / Math.PI)}°` : "";
    karte.text(e.ende, `${r}${zuEng(e) ? ` < ${min} m` : ""} · ${Math.round(l)} m${grad}`, farbe);
  }

  return { klick, vorschau, abbrechen, bogen };
})();
