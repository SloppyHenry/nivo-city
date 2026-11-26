// Punktdaten-Werkzeuge: „Licht & Schilder“ (P: Neon-Schilder, Laternen, Ampeln -> <plan>.props.json) und
// „Spielorte“ (O: Startpunkte, Parkplätze, Haltestellen -> <plan>.spots.json). Nur Daten und Anzeige im
// Editor; das Spiel liest die Dateien noch nicht. Klick setzt, Rechtsklick löscht, R dreht, Esc bricht ab.
"use strict";

const Marker = (() => {
  const KONFIG = {
    props: { werkzeug: "props", datei: "props", taste: "p", titel: "Licht & Schilder", ebene: "props", arten: {
      schild: { text: "Neon-Schild", farbe: FARBE.NEON_PINK }, laterne: { text: "Laterne", farbe: FARBE.NEON_YELLOW },
      ampel: { text: "Ampel", farbe: FARBE.NEON_GREEN } },
      hinweis: "Art rechts wählen · <kbd>Klick</kbd> setzt, rastet am Gehweg ein (Ampel nur an Kreuzungen, <kbd>Alt</kbd> = frei) · <kbd>Rechtsklick</kbd> löscht · Das Spiel liest das noch nicht" },
    spots: { werkzeug: "spots", datei: "spots", taste: "o", titel: "Spielorte", ebene: "spots", arten: {
      start: { text: "Startpunkt", farbe: FARBE.NEON_CYAN }, parkplatz: { text: "Parkplatz", farbe: FARBE.NEON_VIOLET },
      haltestelle: { text: "Haltestelle", farbe: FARBE.NEON_ORANGE } },
      hinweis: "Art rechts wählen · <kbd>Klick</kbd> setzt · <kbd>R</kbd> dreht · <kbd>Rechtsklick</kbd> löscht · Das Spiel liest das noch nicht" },
  };
  const stores = {};

  function erzeuge(k) {
    let liste = [], art = Object.keys(k.arten)[0], rot = 0, ui = null, rueck = [], vor = [];
    const aktiv = () => S.werkzeug === k.werkzeug;
    const speichern = () => fetch(`/api/daten/${k.datei}`, { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ version: 1, [k.datei]: liste }) }).catch(() => meldung(`${k.titel} konnten nicht gespeichert werden. Läuft der Editor-Server noch?`, true));
    function aendere(neu, text) {
      rueck.push(liste); liste = neu; if (rueck.length > 50) rueck.shift();
      Verlauf.merke(k.datei, text); speichern(); zaehler(); zeichnen();
    }
    const tausche = (von, nach) => { nach.push(liste); liste = von.pop(); speichern(); zaehler(); zeichnen(); };
    Verlauf.registriere(k.datei, { leeren() { vor = []; }, zurueck() { if (rueck.length) tausche(rueck, vor); }, wiederholen() { if (vor.length) tausche(vor, rueck); } });

    const zaehler = () => { if (ui) ui.querySelector(".zaehl").textContent = `${liste.length} gesetzt`; };

    function setzen(maus) {
      const platz = Strassenrand.einrasten(maus, art);
      if (!platz.ok) { meldung(platz.grund, true); return; }
      const p = platz.p;
      const eintrag = { typ: art, x: Math.round(p[0] * 10) / 10, z: Math.round(p[1] * 10) / 10, rot: platz.rot === null ? rot : Math.round(platz.rot) };
      if (art === "schild") eintrag.text = (ui.querySelector("#mk-text") || {}).value || "NEON";
      if (art === "start" || art === "haltestelle") eintrag.name = (ui.querySelector("#mk-name") || {}).value || "";
      aendere([...liste, eintrag], `${k.arten[art].text} gesetzt`);
    }
    function loeschen(p) {
      let best = -1, bd = 14 / karte.skala;
      liste.forEach((e, i) => { const d = Kurven.dist(p, [e.x, e.z]); if (d < bd) { bd = d; best = i; } });
      if (best >= 0) aendere(liste.filter((_, i) => i !== best), `${k.arten[liste[best].typ].text} gelöscht`);
    }

    function symbol(e, alpha = 1) {
      const c = karte.ctx, a = k.arten[e.typ];
      if (!a) return;
      const r = 5 / karte.skala;
      c.save(); c.globalAlpha = alpha; c.translate(e.x, e.z); c.rotate((e.rot * Math.PI) / 180);
      c.fillStyle = a.farbe; c.strokeStyle = a.farbe; c.lineWidth = 1.5 / karte.skala;
      if (e.typ === "schild") c.fillRect(-r * 1.4, -r * 0.5, r * 2.8, r);
      else if (e.typ === "ampel") { for (let i = -1; i <= 1; i++) { c.beginPath(); c.arc(0, i * r * 0.7, r * 0.3, 0, 7); c.fill(); } }
      else if (e.typ === "start") { c.beginPath(); c.moveTo(-r, r); c.lineTo(0, -r * 1.3); c.lineTo(r, r); c.closePath(); c.fill(); }
      else if (e.typ === "parkplatz") c.strokeRect(-r, -r, r * 2, r * 2);
      else if (e.typ === "haltestelle") { c.beginPath(); c.arc(0, 0, r, 0, 7); c.stroke(); c.fillRect(-r * 0.2, -r * 0.8, r * 0.4, r * 1.6); }
      else { c.beginPath(); c.arc(0, 0, r * 0.6, 0, 7); c.fill(); c.globalAlpha = alpha * 0.3; c.beginPath(); c.arc(0, 0, r * 2, 0, 7); c.fill(); }
      c.restore();
    }

    function vorschau() {
      for (const e of S.ebenen[k.ebene] ? liste : []) { symbol(e); if (e.text || e.name) karte.text([e.x, e.z + 10 / karte.skala], e.text || e.name, k.arten[e.typ].farbe); }
      if (aktiv() && S.maus) {
        const platz = Strassenrand.einrasten(S.maus, art);
        symbol({ typ: art, x: platz.p[0], z: platz.p[1], rot: platz.rot === null ? rot : platz.rot }, platz.ok ? 0.6 : 0.2);
        if (!platz.ok) karte.kreis(platz.p, 0, FARBE.NEON_PINK, false, 10);
      }
    }

    function baueUi() {
      ui = Ops.panel(`${k.datei}-panel`, k.titel, k.werkzeug);
      const extra = k.datei === "props" ? '<label class="feld"><span>Schild-Text</span><input id="mk-text" value="NEON" size="12"></label>'
        : '<label class="feld"><span>Name (Start, Haltestelle)</span><input id="mk-name" placeholder="optional"></label>';
      ui.innerHTML = `<div class="arten">${Object.entries(k.arten).map(([id, a]) => `<button data-art="${id}"><i style="background:${a.farbe}"></i>${a.text}</button>`).join("")}</div>
        ${extra}<p class="hilfe"><span class="zaehl"></span> · ${k.hinweis}</p>`;
      ui.querySelectorAll("[data-art]").forEach((b) => b.addEventListener("click", () => {
        art = b.dataset.art; ui.querySelectorAll("[data-art]").forEach((x) => x.classList.toggle("aktiv", x === b)); zeichnen();
      }));
      ui.querySelector(`[data-art=${art}]`).classList.add("aktiv");
      Hilfe.hinweis(k.werkzeug, k.hinweis);
    }

    async function init() {
      baueUi();
      try { liste = (await (await fetch(`/api/daten/${k.datei}`, { cache: "no-store" })).json())[k.datei] || []; } catch (_) { liste = []; }
      zaehler(); zeichnen();
    }
    const entferne = (idx) => { if (idx.size) aendere(liste.filter((_, i) => !idx.has(i)), `${idx.size} ${k.titel} gelöscht`); };
    return { init, vorschau, setzen, loeschen, entferne, aktiv, drehen: () => { rot = (rot + 45) % 360; zeichnen(); }, liste: () => liste };
  }

  function start() {
    let leer = false;
    for (const k of Object.values(KONFIG)) stores[k.datei] = erzeuge(k);
    const aktiv = () => Object.values(stores).find((s) => s.aktiv());
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); for (const s of Object.values(stores)) s.vorschau(); };
    karte.canvas.addEventListener("mousedown", (ev) => {
      const s = aktiv();
      if (!s || leer || !S.netz || ev.button === 1) return;
      if (ev.button !== 0 && ev.button !== 2) return;
      ev.stopImmediatePropagation(); ev.preventDefault();
      const p = Ops.wPunkt(ev);
      if (ev.button === 0) s.setzen(p); else s.loeschen(p);
    }, true);
    window.addEventListener("keydown", (ev) => {
      if (ev.key === " ") leer = true;
      if (Ops.imFeld(ev) || ev.metaKey || ev.ctrlKey || ev.altKey) return;
      const k = ev.key.toLowerCase();
      const ziel = Object.values(KONFIG).find((c) => c.taste === k);
      if (ziel) { Werkzeuge.setzeWerkzeug(ziel.werkzeug); ev.preventDefault(); }
      else if (k === "r" && aktiv()) { aktiv().drehen(); ev.preventDefault(); }
    }, true);
    window.addEventListener("keyup", (ev) => { if (ev.key === " ") leer = false; });
    for (const s of Object.values(stores)) s.init();
  }
  window.addEventListener("load", start);
  return { stores };
})();
