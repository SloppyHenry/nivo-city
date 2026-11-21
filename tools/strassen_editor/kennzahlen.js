// Stadt-Kennzahlen (Panel „Kennzahlen“): Straßen-km, Gebäude und Grünanteil je Viertel und gesamt.
// Grün = Anteil der Viertelfläche, den Kronen und Pflanzen bedecken (Baum 3 m, Busch 1,2 m Radius).
"use strict";

const Kennzahlen = (() => {
  let ui = null;
  const de = (n, d = 0) => n.toLocaleString("de-DE", { maximumFractionDigits: d, minimumFractionDigits: d });
  const drin = (p, r) => p[0] >= r[0] && p[0] <= r[2] && p[1] >= r[1] && p[1] <= r[3];

  // Alle Straßenlinien (Graph ohne gelöschte, plus ungeprüfte neue).
  function linien() {
    const weg = new Set(offen().filter((o) => o.op === "remove").map((o) => JSON.stringify(o.points)));
    const out = S.netz.graph.edges.filter((e) => !weg.has(JSON.stringify(e.points))).map((e) => kantenPunkte(e));
    for (const o of offen()) if (o.op === "add" && o.kind !== "gleis") out.push(o.points);
    return out;
  }

  const strassenM = (ls, r) => ls.reduce((s, pts) => {
    for (let i = 0; i + 1 < pts.length; i++) {
      const a = pts[i], b = pts[i + 1], l = Kurven.dist(a, b), n = Math.max(1, Math.ceil(l / 4));
      for (let k = 0; k < n; k++) if (!r || drin([a[0] + ((b[0] - a[0]) * (k + 0.5)) / n, a[1] + ((b[1] - a[1]) * (k + 0.5)) / n], r)) s += l / n;
    }
    return s;
  }, 0);

  // Grün = Fläche der Baumkronen/Büsche/Pflanzen im Viertel (Radius je Art) im Verhältnis zur Viertelfläche.
  const RADIUS = { baeume: 3, buesche: 1.2, blumen: 0.6, gras: 0.5 };
  function gruenAnteil(r) {
    const objs = [...Bepf.objects, ...Bepf.genCache.flat()];
    let m2 = 0;
    for (const o of objs) {
      if (!drin([o.x, o.z], r)) continue;
      const ra = RADIUS[(o.key || "").split("/")[0]] || 0.5;
      m2 += Math.PI * ra * ra;
    }
    return Math.min(1, m2 / Math.max(1, (r[2] - r[0]) * (r[3] - r[1])));
  }

  function zeilen() {
    const ls = linien();
    const geb = Gebaeude.eintraege();
    const pflanzen = Bepflanzung.anzahl();
    const mitte = (p) => [p.reduce((a, q) => a + q[0], 0) / p.length, p.reduce((a, q) => a + q[1], 0) / p.length];
    const gen = Gebaeude.bestandAktiv().map(mitte);
    const ha = (S.netz.plan.areas || []).reduce((a, g) => a + Math.abs((g.rect[2] - g.rect[0]) * (g.rect[3] - g.rect[1])), 0) / 10000;
    const zeilen = [{ name: "Ganze Stadt", ha, km: strassenM(ls) / 1000, geb: geb.length, gen: gen.length, gruen: null, pflanzen }];
    const zaehler = {};
    for (const v of Viertel.liste()) {
      zaehler[v.typ] = (zaehler[v.typ] || 0) + 1;
      zeilen.push({
        name: `${Viertel.ARTEN[v.typ].text} ${zaehler[v.typ]}`, farbe: Viertel.ARTEN[v.typ].farbe,
        ha: Viertel.flaeche(v) / 10000, km: strassenM(ls, v.rect) / 1000,
        geb: geb.filter((e) => drin([e.x, e.z], v.rect)).length, gen: gen.filter((p) => drin(p, v.rect)).length, gruen: gruenAnteil(v.rect),
      });
    }
    return zeilen;
  }

  function zeigen() {
    if (!ui || !ui.open || !S.netz || typeof Gebaeude === "undefined") return;
    const z = zeilen();
    ui.querySelector(".inhalt").innerHTML = `<table class="kuerzel"><tr><td></td><td>ha</td><td>km</td><td>Eigene</td><td>Generiert</td><td>Grün</td></tr>` +
      z.map((r) => `<tr><td>${r.farbe ? `<span style="color:${r.farbe}">■</span> ` : ""}<b>${r.name}</b></td><td>${r.ha === null ? "–" : de(r.ha, 1)}</td>` +
        `<td>${de(r.km, 1)}</td><td>${de(r.geb)}</td><td>${de(r.gen)}</td><td>${r.gruen === null ? de(r.pflanzen) + " Pfl." : de(r.gruen * 100) + " %"}</td></tr>`).join("") + "</table>" +
      `<p class="hilfe">Straßen und Gebäude je Viertel zählen, was darin liegt. Viertel malst du mit dem Werkzeug Viertel (Q).</p>`;
  }

  function init() {
    Ops.panel("kennzahlen-panel", "Kennzahlen", null);
    ui = document.getElementById("kennzahlen-panel");
    ui.hidden = false; ui.open = false;
    document.querySelector("aside").append(ui); // ans Ende, vor „Ebenen“ wäre auch möglich
    ui.addEventListener("toggle", zeigen);
    setInterval(zeigen, 1500);
  }
  window.addEventListener("load", init);
  return { zeilen };
})();
