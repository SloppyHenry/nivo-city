// „Beheben“-Knopf an eindeutigen Problemen der Liste:
//  - Kurve zu eng: die Kurve wird aus den Endrichtungen neu gerundet (mit dem Wunschradius der Straßenart),
//  - Stummel: das zu kurze Stück wird gelöscht.
// Der Knopf erscheint nur, wenn es genau eine saubere Lösung gibt; geprüft wird danach wie immer in Godot.
"use strict";

const Behoben = (() => {
  const NAH = 3; // m: Problemstelle liegt auf dem Stück
  const sub = Kurven.sub;
  const norm = (a) => { const l = Math.hypot(a[0], a[1]) || 1; return [a[0] / l, a[1] / l]; };

  // Stück an der Problemstelle: Graph-Kante (nicht gelöscht) oder ungeprüfte neue Straße.
  function stueck(v) {
    const p = [v.x, v.z];
    const weg = new Set(offen().filter((o) => o.op === "remove").map((o) => JSON.stringify(o.points)));
    let best = null;
    const prufe = (pts, kopf) => {
      const d = Kurven.naechster(p, pts).d;
      if (d < NAH && (!best || d < best.d)) best = { d, pts, ...kopf };
    };
    for (const e of S.netz.graph.edges) if (!weg.has(JSON.stringify(e.points))) prufe(e.points, { cls: e.class, kind: e.kind || "strasse", alt: e });
    for (const o of offen()) if (o.op === "add" && o.kind !== "gleis") prufe(o.points, { cls: o.class, kind: o.kind, alt: o });
    return best;
  }

  function neueKurve(s) {
    const pts = s.pts, n = pts.length;
    if (n < 3) return null;
    const A = pts[0], B = pts[n - 1];
    const d0 = norm(sub(pts[1], pts[0])), d1 = norm(sub(pts[n - 1], pts[n - 2]));
    const det = d0[0] * d1[1] - d0[1] * d1[0];
    if (Math.abs(det) < 0.05) return null; // (fast) parallele Enden: keine eindeutige Ecke
    const w = sub(B, A);
    const t = (w[0] * d1[1] - w[1] * d1[0]) / det;
    const sS = (d0[0] * w[1] - d0[1] * w[0]) / det;
    if (t <= 1 || sS <= 1) return null;
    const P = [A[0] + d0[0] * t, A[1] + d0[1] * t];
    const k = S.klassen[s.cls];
    const g = Kurven.glaetten([A, P, B], k, S.netz.rules);
    return g.verstoesse.length ? null : g.punkte;
  }

  const typFuer = (cls) => ((S.netz.street_types || []).find((t) => t.classes && t.classes.includes(cls) && t.id !== "einbahn") || {}).id;

  // Plan für ein Problem: { text, ops } oder null.
  function plan(v) {
    const s = stueck(v);
    if (!s) return null;
    if (v.rule === "curve_radius" || v.regel === "curve_radius") {
      const punkte = neueKurve(s);
      if (!punkte) return null;
      const add = { op: "add", kind: s.kind, class: s.cls, name: "", points: punkte.map(Ops.r2) };
      if (s.kind === "strasse") add.type = typFuer(s.cls);
      return { text: "Kurve weiter gerundet", ops: [Ops.loeschOp({ kind: s.kind, class: s.cls, points: s.pts }), add] };
    }
    if (v.rule === "stub" && Kurven.laenge(s.pts) <= S.netz.rules.min_stub + 1) {
      return { text: "Stummel gelöscht", ops: [Ops.loeschOp({ kind: s.kind, class: s.cls, points: s.pts })] };
    }
    return null;
  }

  function behebe(v) {
    const p = plan(v);
    if (!p) { meldung("Hier gibt es keine eindeutige Lösung mehr.", true); return; }
    Ops.anhaengen(p.ops, p.text);
    meldung(`${p.text} (ungeprüft) – „Prüfen lassen“ bestätigt es`);
  }

  function ergaenze() {
    if (!S.netz) return;
    const lis = document.querySelectorAll("#verstoesse li[data-x]");
    S.netz.report.violations.forEach((v, i) => {
      const li = lis[i];
      if (!li || !plan(v)) return;
      const b = document.createElement("button");
      b.className = "op-weg"; b.textContent = "Beheben";
      b.title = "Behebt das Problem automatisch";
      b.addEventListener("click", (ev) => { ev.stopPropagation(); behebe(v); });
      li.appendChild(b);
    });
  }

  function init() {
    const orig = Seite.verstoesse;
    Seite.verstoesse = () => { orig(); ergaenze(); };
  }
  window.addEventListener("load", init);
  return { plan, behebe };
})();
