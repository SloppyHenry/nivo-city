// Werkzeug „Löschen“ (X), für alle Objektarten gleich: Straßen und Wege, Gebäude (eigene und
// generierte), Pflanzen und Pflanzflächen, Licht & Schilder, Spielorte, Viertel.
// Klick löscht das Objekt unter der Maus, Ziehen wählt alles im Rechteck, Shift+Klick nimmt einzelne
// dazu oder weg, Entf löscht die Auswahl. Es zählen nur Objekte sichtbarer Ebenen.
"use strict";

const Loeschen = (() => {
  let gew = [], band = null, hover = null, ui = null, leertaste = false;
  const aktiv = () => S.werkzeug === "loeschen";
  const NAMEN = { strasse: "Straßenstücke", gebaeude: "Gebäude", pflanze: "Pflanzen", flaeche: "Pflanzflächen",
    props: "Licht & Schilder", spots: "Spielorte", viertel: "Viertel" };
  const mitte = (p) => [p.reduce((a, q) => a + q[0], 0) / p.length, p.reduce((a, q) => a + q[1], 0) / p.length];
  const ecken = (r) => [[r[0], r[1]], [r[2], r[1]], [r[2], r[3]], [r[0], r[3]]];
  const norm = (a, b) => [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[0], b[0]), Math.max(a[1], b[1])];
  const gleich = (a, b) => a.art === b.art && a.id === b.id;
  const fangM = () => 10 / karte.skala;

  // Alles außer Straßen; Reihenfolge = Vorrang beim Klick (Punkte vor Flächen).
  function objekte() {
    const out = [];
    for (const k of ["props", "spots"]) {
      if (S.ebenen[k]) Marker.stores[k].liste().forEach((e, i) => out.push({ art: k, id: i, p: [e.x, e.z] }));
    }
    if (S.ebenen.gruen) Bepf.objects.forEach((o, i) => out.push({ art: "pflanze", id: i, p: [o.x, o.z] }));
    for (const k of GebEntfernen.kandidaten()) {
      if (k.art === "eigen" && !S.ebenen.eigene) continue;
      out.push({ art: "gebaeude", id: `${k.art}:${k.i}`, poly: k.poly, ref: k });
    }
    if (S.ebenen.gruen) {
      Bepf.areas.forEach((a, i) => out.push(a.shape === "line"
        ? { art: "flaeche", id: i, linie: a.points } : { art: "flaeche", id: i, poly: a.points }));
    }
    if (S.ebenen.viertel) Viertel.liste().forEach((v) => out.push({ art: "viertel", id: v.id, poly: ecken(v.rect) }));
    return out;
  }

  // Straßenstück aus Werkzeuge.trefferKante ({art: "kante"|"weg", i, liste}).
  const strasse = (k) => (k.art === "kante" ? { art: "strasse", id: `g${k.i}`, i: k.i } : { art: "strasse", id: `${k.liste}${k.i}`, i: k.i, liste: k.liste });
  const kante = (o) => (o.liste ? S.netz.plan[o.liste][o.i] : S.netz.graph.edges[o.i]);
  const kantenLinie = (o) => (o.liste ? kante(o).points : kantenPunkte(kante(o)));

  function treffer(p) {
    const os = objekte();
    let best = null, bd = fangM();
    for (const o of os) if (o.p && Kurven.dist(p, o.p) < bd) { bd = Kurven.dist(p, o.p); best = o; }
    if (best) return best;
    const geb = os.filter((o) => o.art === "gebaeude").reverse().find((o) => Bepf.pointInPoly(p, o.poly));
    if (geb) return geb;
    const k = Werkzeuge.trefferKante(p);
    if (k) return strasse(k);
    const linieNah = (o) => o.linie && Kurven.naechster(p, o.linie).d < Math.max(3, fangM());
    return os.filter((o) => o.art !== "gebaeude" && !o.p).reverse()
      .find((o) => linieNah(o) || (o.poly && Bepf.pointInPoly(p, o.poly))) || null;
  }

  function imRechteck(r) {
    const drin = (q) => q[0] >= r[0] && q[0] <= r[2] && q[1] >= r[1] && q[1] <= r[3];
    const out = objekte().filter((o) => drin(o.p || mitte(o.poly || o.linie)));
    for (const i of Mehrfach.kantenImRechteck(r)) out.push(strasse({ art: "kante", i }));
    return out;
  }

  function waehle(liste, umschalten) {
    for (const t of liste) {
      const k = gew.findIndex((x) => gleich(x, t));
      if (k < 0) gew.push(t);
      else if (umschalten) gew.splice(k, 1);
    }
    zeigen(); zeichnen();
  }

  const zusammenfassung = (liste) => Object.keys(NAMEN)
    .map((a) => [a, liste.filter((o) => o.art === a).length]).filter(([, n]) => n)
    .map(([a, n]) => `${n} ${NAMEN[a]}`).join(" · ");

  async function gruenLoeschen(obj, fl) {
    if (!obj.size && !fl.size) return;
    Bepf.pushUndo(`${obj.size + fl.size} Pflanzen/Flächen gelöscht`);
    Bepf.objects = Bepf.objects.filter((_, i) => !obj.has(i));
    Bepf.areas = Bepf.areas.filter((_, i) => !fl.has(i));
    if (fl.size) await Bepf.regeneriereGespeichert();
    await Bepf.speichern(false);
  }

  async function loeschen(liste) {
    if (!liste.length) return;
    const von = (art) => liste.filter((o) => o.art === art);
    const ids = (art) => new Set(von(art).map((o) => o.id));
    const text = zusammenfassung(liste);
    gew = []; hover = null;
    const str = von("strasse");
    if (str.length) Ops.anhaengen(str.map((o) => Ops.loeschOp(kante(o))), `${str.length} Straßenstücke gelöscht`);
    const geb = von("gebaeude");
    if (geb.length) GebEntfernen.entferneListe(geb.map((o) => o.ref));
    for (const k of ["props", "spots"]) Marker.stores[k].entferne(ids(k));
    Viertel.entferne(ids("viertel"));
    await gruenLoeschen(ids("pflanze"), ids("flaeche"));
    meldung(`${text} gelöscht${str.length ? " (Straßen ungeprüft)" : ""}`);
    zeigen(); zeichnen();
  }

  function zeigen() {
    if (!ui) return;
    ui.innerHTML = gew.length
      ? `<p><b>${gew.length} gewählt:</b> ${zusammenfassung(gew)}</p>
        <div class="zeile"><button id="lo-weg" class="primaer">Alle löschen (Entf)</button><button id="lo-nix">Auswahl aufheben</button></div>`
      : `<p class="leise">Klick löscht, was unter der Maus liegt. Ziehen wählt alles im Rechteck, <kbd>Shift</kbd>+Klick einzelne. Es zählen nur sichtbare Ebenen.</p>`;
    const w = ui.querySelector("#lo-weg"); if (w) w.onclick = () => loeschen(gew);
    const n = ui.querySelector("#lo-nix"); if (n) n.onclick = () => { gew = []; zeigen(); zeichnen(); };
  }

  function umriss(o, farbe) {
    const c = karte.ctx;
    if (o.art === "strasse") {
      const k = S.klassen[kante(o).class];
      karte.linie(kantenLinie(o), farbe, (k ? k.road_width : 4) + 4, 4);
    } else if (o.p) karte.kreis(o.p, 0, farbe, false, 9);
    else if (o.linie) karte.linie(o.linie, farbe, 0, 4);
    else {
      c.beginPath(); o.poly.forEach((q, i) => (i ? c.lineTo(q[0], q[1]) : c.moveTo(q[0], q[1]))); c.closePath();
      c.strokeStyle = farbe; c.lineWidth = 3 / karte.skala; c.stroke();
    }
  }

  function vorschau() {
    if (!aktiv() || !S.netz) return;
    karte.ctx.save();
    for (const o of gew) umriss(o, FARBE.NEON_YELLOW);
    if (hover && !band) umriss(hover, FARBE.NEON_PINK);
    if (band && Kurven.dist(band.a, band.b) * karte.skala > 6) karte.rechteck(norm(band.a, band.b), FARBE.NEON_YELLOW, false);
    karte.ctx.restore();
  }

  function runter(ev) {
    if (!aktiv() || !S.netz || ev.button !== 0 || leertaste) return; // Schieben macht Werkzeuge
    ev.stopImmediatePropagation(); ev.preventDefault();
    const p = Ops.wPunkt(ev);
    band = { a: p, b: p, shift: ev.shiftKey };
  }
  function bewegen(ev) {
    if (!aktiv() || !S.netz) return;
    const p = Ops.wPunkt(ev);
    if (band) band.b = p; else hover = treffer(p);
    zeichnen();
  }
  function hoch() {
    if (!band) return;
    const b = band; band = null;
    if (Kurven.dist(b.a, b.b) * karte.skala > 6) {
      if (!b.shift) gew = [];
      waehle(imRechteck(norm(b.a, b.b)), false);
      return;
    }
    const t = treffer(b.b);
    if (t && b.shift) waehle([t], true);
    else if (t) loeschen([t]);
    else zeichnen();
  }

  function taste(ev) {
    if (ev.key === " ") leertaste = ev.type === "keydown";
    if (ev.type !== "keydown" || !aktiv() || Ops.imFeld(ev)) return;
    if ((ev.key === "Delete" || ev.key === "Backspace") && gew.length) {
      loeschen(gew); ev.preventDefault(); ev.stopImmediatePropagation();
    } else if (ev.key === "Escape") { gew = []; band = null; zeigen(); zeichnen(); }
  }

  function init() {
    ui = Ops.panel("loeschen-panel", "Löschen", "loeschen");
    zeigen();
    Hilfe.hinweis("loeschen", "<kbd>Klick</kbd> löscht alles (Straße, Gebäude, Pflanze, Schild, Viertel) · <kbd>Ziehen</kbd> wählt im Rechteck · <kbd>Shift</kbd>+Klick wählt einzeln · <kbd>Entf</kbd> löscht die Auswahl");
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    karte.canvas.addEventListener("mousedown", runter, true);
    window.addEventListener("mousemove", bewegen);
    window.addEventListener("mouseup", hoch);
    window.addEventListener("keydown", taste, true);
    window.addEventListener("keyup", taste, true);
  }
  window.addEventListener("load", init);
  return { aktiv };
})();
