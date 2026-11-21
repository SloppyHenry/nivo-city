// Verkehrs- und Erreichbarkeitsansicht (Knopf „Verkehr“ in der Gruppe Ansicht):
// Sackgassen, unerreichbare Teile (nicht mit dem größten Netz verbunden) und grobe Auslastung
// (wie oft Wege zwischen zufälligen Kreuzungen über ein Stück laufen). Rein JS, aus dem angezeigten Netz.
"use strict";

const Verkehr = (() => {
  let an = false, erg = null, schluessel = "", ui = null;
  const TOL = 3; // m: Enden näher als das gelten als verbunden

  // Netz aus Graph (ohne gelöschte) plus ungeprüfte neue Straßen; Knoten per Nähe zusammenfassen.
  function netz() {
    const knoten = [], kanten = [];
    const finde = (p) => {
      let i = knoten.findIndex((q) => Math.hypot(q[0] - p[0], q[1] - p[1]) < TOL);
      if (i < 0) { knoten.push([p[0], p[1]]); i = knoten.length - 1; }
      return i;
    };
    const weg = new Set(offen().filter((o) => o.op === "remove").map((o) => JSON.stringify(o.points)));
    const roh = [];
    for (const e of S.netz.graph.edges) if (!weg.has(JSON.stringify(e.points))) roh.push({ pts: kantenPunkte(e), cls: e.class });
    for (const o of offen()) if (o.op === "add" && o.kind !== "gleis") roh.push({ pts: o.points, cls: o.class });
    for (const r of roh) {
      const a = finde(r.pts[0]), b = finde(r.pts[r.pts.length - 1]);
      if (a !== b) kanten.push({ a, b, pts: r.pts, l: Kurven.laenge(r.pts), cls: r.cls, last: 0 });
    }
    return { knoten, kanten };
  }

  function nachbarn(n) {
    const adj = n.knoten.map(() => []);
    n.kanten.forEach((k, i) => { adj[k.a].push([k.b, i]); adj[k.b].push([k.a, i]); });
    return adj;
  }

  function teile(n, adj) {
    const comp = new Array(n.knoten.length).fill(-1);
    const groessen = [];
    n.knoten.forEach((_, s) => {
      if (comp[s] >= 0) return;
      const id = groessen.length; let c = 0; const st = [s]; comp[s] = id;
      while (st.length) { const u = st.pop(); c++; for (const [v] of adj[u]) if (comp[v] < 0) { comp[v] = id; st.push(v); } }
      groessen.push(c);
    });
    return { comp, haupt: groessen.indexOf(Math.max(...groessen)), anzahl: groessen.length };
  }

  // Auslastung: kürzeste Wege von ~40 Quellen zu allen Knoten; je Kante zählen, wie viele Wege sie nutzen.
  function auslastung(n, adj, comp, haupt) {
    const ids = n.knoten.map((_, i) => i).filter((i) => comp[i] === haupt);
    const quellen = ids.filter((_, k) => k % Math.max(1, Math.floor(ids.length / 40)) === 0).slice(0, 40);
    for (const s of quellen) {
      const dist = new Array(n.knoten.length).fill(Infinity), vor = new Array(n.knoten.length).fill(-1), fertig = new Set();
      dist[s] = 0;
      const reihe = [[0, s]];
      while (reihe.length) {
        reihe.sort((x, y) => y[0] - x[0]);
        const [d, u] = reihe.pop();
        if (fertig.has(u)) continue;
        fertig.add(u);
        for (const [v, ki] of adj[u]) if (d + n.kanten[ki].l < dist[v]) { dist[v] = d + n.kanten[ki].l; vor[v] = ki; reihe.push([dist[v], v]); }
      }
      const zaehl = new Array(n.knoten.length).fill(1);
      ids.sort((x, y) => dist[y] - dist[x]).forEach((v) => {
        if (vor[v] < 0) return;
        const k = n.kanten[vor[v]], u = k.a === v ? k.b : k.a;
        k.last += zaehl[v]; zaehl[u] += zaehl[v];
      });
    }
  }

  function rechne() {
    const n = netz();
    const adj = nachbarn(n);
    const t = teile(n, adj);
    auslastung(n, adj, t.comp, t.haupt);
    const sack = n.knoten.map((p, i) => ({ p, i })).filter((x) => adj[x.i].length === 1 && t.comp[x.i] === t.haupt);
    const inseln = n.kanten.filter((k) => t.comp[k.a] !== t.haupt);
    const lasten = n.kanten.map((k) => k.last / Math.max(1, (S.klassen[k.cls] || { road_width: 8 }).road_width)).sort((a, b) => a - b);
    erg = { n, sack, inseln, teile: t.anzahl, q1: lasten[Math.floor(lasten.length / 3)] || 0, q2: lasten[Math.floor((lasten.length * 2) / 3)] || 0 };
    panel();
  }

  function panel() {
    if (!ui) return;
    ui.hidden = !an;
    if (!an || !erg) return;
    ui.querySelector(".inhalt").innerHTML = `<p><b>${erg.sack.length} Sackgassen</b> · <b>${erg.teile - 1}</b> abgetrennte ${erg.teile === 2 ? "Teil" : "Teile"} (${erg.inseln.length} Stücke nicht erreichbar)</p>
      <p class="hilfe"><span style="color:${FARBE.NEON_CYAN}">■</span> wenig · <span style="color:${FARBE.NEON_YELLOW}">■</span> mittel · <span style="color:${FARBE.NEON_PINK}">■</span> viel Verkehr (grob, aus zufälligen Wegen)</p>
      <ul>${erg.sack.slice(0, 40).map((s) => `<li data-x="${s.p[0]}" data-z="${s.p[1]}">Sackgasse bei ${Math.round(s.p[0])} / ${Math.round(s.p[1])}</li>`).join("")}
      ${erg.inseln.slice(0, 20).map((k) => `<li class="warn" data-x="${k.pts[0][0]}" data-z="${k.pts[0][1]}"><small>nicht erreichbar:</small> ${Math.round(k.l)} m bei ${Math.round(k.pts[0][0])} / ${Math.round(k.pts[0][1])}</li>`).join("")}</ul>`;
    ui.querySelectorAll("li[data-x]").forEach((li) => li.addEventListener("click", () => { karte.mitte = [+li.dataset.x, +li.dataset.z]; karte.skala = Math.max(karte.skala, 3); zeichnen(); }));
  }

  function vorschau() {
    if (!an || !S.netz) return;
    const k = [S.ops.length, S.angewendet, S.netz.graph.edges.length].join("|");
    if (k !== schluessel) { schluessel = k; rechne(); }
    for (const e of erg.n.kanten) {
      const w = S.klassen[e.cls] || { road_width: 8 };
      const l = e.last / Math.max(1, w.road_width);
      karte.linie(e.pts, l >= erg.q2 ? FARBE.NEON_PINK : l >= erg.q1 ? FARBE.NEON_YELLOW : FARBE.NEON_CYAN, w.road_width * 0.8, 2);
    }
    for (const e of erg.inseln) karte.linie(e.pts, ROT, 0, 3, [6, 4]);
    for (const s of erg.sack) { karte.kreis(s.p, 7, FARBE.NEON_ORANGE, false, 8); karte.text(s.p, "Sackgasse", FARBE.NEON_ORANGE); }
  }

  function umschalten(neu = !an) {
    an = neu;
    schluessel = "";
    document.getElementById("verkehr-knopf").classList.toggle("aktiv", an);
    if (an) { ui.open = true; }
    panel();
    zeichnen();
  }

  function init() {
    Ops.panel("verkehr-panel", "Verkehr", null);
    ui = document.getElementById("verkehr-panel");
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    document.getElementById("verkehr-knopf").onclick = () => umschalten();
  }
  window.addEventListener("load", init);
  return { umschalten };
})();
