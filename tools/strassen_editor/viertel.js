// Werkzeug „Viertel“ (Q): Fläche als Wohnen/Gewerbe/Industrie/Park einfärben und füllen lassen.
// Füllen nutzt die vorhandenen Endpunkte: /api/gebaeude/auffuellen (Gebäude) und den
// Bepflanzungs-Generator (Pflanzfläche). Daten: <plan>.districts.json (das Spiel liest sie noch nicht).
"use strict";

const Viertel = (() => {
  const ARTEN = {
    wohnen: { text: "Wohnen", farbe: FARBE.NEON_CYAN, preset: "park", dichte: 0.3,
      geb: ["haeuser/stadthaus_wohnen", "altstadt/haus_mansard", "altstadt/haus_schmal", "altstadt/haus_erker",
        "hochhaeuser/mt_wohn", "hochhaeuser/mt_loft", "hochhaeuser/wohnturm", "stadtbauten/supermarkt"] },
    gewerbe: { text: "Gewerbe", farbe: FARBE.NEON_YELLOW, preset: "wiese", dichte: 0.15,
      geb: ["haeuser/stadthaus_laden", "altstadt/haus_baecker", "altstadt/haus_bar", "altstadt/haus_buch",
        "stadtbauten/buero_mittel", "stadtbauten/kaufhaus", "stadtbauten/diner", "bahnhofsviertel/imbiss_zeile"] },
    industrie: { text: "Industrie", farbe: FARBE.NEON_ORANGE, preset: "wiese", dichte: 0.08,
      geb: ["stadtbauten/halle_werkstatt", "stadtbauten/halle_kuehl", "stadtbauten/lagerhalle", "werkviertel/fabrik_shed",
        "hinterhoefe/werkhof", "industrie/containerstapel", "industrie/lkw_umschlag", "industrie/giesserei"] },
    park: { text: "Park", farbe: FARBE.NEON_GREEN, preset: "park", dichte: 1, geb: [] },
  };
  let liste = [], gewaehlt = null, art = "wohnen", rechteck = null, leertaste = false, ui = null;
  let rueck = [], vor = [];
  const aktiv = () => S.werkzeug === "viertel";
  const flaeche = (v) => Math.abs((v.rect[2] - v.rect[0]) * (v.rect[3] - v.rect[1]));
  const ecken = (r) => [[r[0], r[1]], [r[2], r[1]], [r[2], r[3]], [r[0], r[3]]];
  const norm = (a, b) => [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[0], b[0]), Math.max(a[1], b[1])].map((v) => Math.round(v * 10) / 10);
  const drin = (p, v) => p[0] >= v.rect[0] && p[0] <= v.rect[2] && p[1] >= v.rect[1] && p[1] <= v.rect[3];
  const post = (pfad, daten) => fetch(pfad, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(daten) });

  function speichern() {
    post("/api/daten/viertel", { version: 1, viertel: liste })
      .catch(() => meldung("Viertel konnten nicht gespeichert werden. Läuft der Editor-Server noch?", true));
  }
  function aendere(neu, text) {
    rueck.push(liste); liste = neu; if (rueck.length > 50) rueck.shift();
    Verlauf.merke("viertel", text);
    speichern(); panel(); zeichnen();
  }
  const tausche = (von, nach) => { nach.push(liste); liste = von.pop(); gewaehlt = null; speichern(); panel(); zeichnen(); };
  Verlauf.registriere("viertel", {
    leeren() { vor = []; },
    zurueck() { if (rueck.length) tausche(rueck, vor); },
    wiederholen() { if (vor.length) tausche(vor, rueck); },
  });

  async function fuellen(v) {
    const spec = ARTEN[v.typ];
    const teile = [];
    const keys = spec.geb.filter((k) => Gebaeude.schluessel().includes(k));
    if (ui.querySelector("#vi-geb").checked && keys.length) {
      meldung("Fülle Viertel mit Gebäuden …");
      try {
        const r = await (await post("/api/gebaeude/auffuellen", { area: ecken(v.rect), keys, taken: Gebaeude.polys() })).json();
        const neu = r.eintraege || [];
        if (neu.length) Gebaeude.ergaenze(neu, `${neu.length} Gebäude im Viertel „${spec.text}“`);
        teile.push(`${neu.length} Gebäude`);
      } catch (_) { meldung("Gebäude füllen ging nicht. Läuft Godot? Nochmal versuchen.", true); return; }
    }
    if (ui.querySelector("#vi-gruen").checked && Bepf.katalog) {
      const a = Bepf.defaultArea(spec.preset);
      a.shape = "polygon"; a.points = ecken(v.rect); a.density = spec.dichte; a.seed = Math.floor(Math.random() * 9999);
      Bepf.pushUndo(`Bepflanzung im Viertel „${spec.text}“`);
      Bepf.areas.push(a);
      await Bepf.regeneriereGespeichert();
      Bepf.speichern(false);
      const n = (Bepf.genCache[Bepf.genCache.length - 1] || []).length;
      teile.push(`${n} Pflanzen`);
    }
    meldung(`Viertel „${spec.text}“ gefüllt: ${teile.join(", ") || "nichts ausgewählt"}`);
    zeichnen();
  }

  function panel() {
    if (!ui) return;
    ui.querySelectorAll("[data-art]").forEach((b) => b.classList.toggle("aktiv", b.dataset.art === art));
    const v = liste.find((x) => x.id === gewaehlt);
    ui.querySelector("#vi-info").textContent = v
      ? `${ARTEN[v.typ].text}: ${Math.round(flaeche(v) / 100) / 100} ha gewählt` : `${liste.length} Viertel · zieh ein Rechteck auf`;
    ui.querySelector("#vi-fuellen").disabled = !v;
    ui.querySelector("#vi-weg").disabled = !v;
  }

  function loeschen() {
    if (gewaehlt === null) return;
    aendere(liste.filter((x) => x.id !== gewaehlt), "Viertel gelöscht");
    gewaehlt = null; panel();
  }

  function runter(ev) {
    if (!aktiv() || ev.button !== 0 || leertaste || !S.netz) return;
    ev.stopImmediatePropagation(); ev.preventDefault();
    const p = Ops.wPunkt(ev);
    rechteck = [p, p];
  }
  function bewegen(ev) {
    if (aktiv() && rechteck) { rechteck[1] = Ops.wPunkt(ev); zeichnen(); }
  }
  function hoch() {
    if (!rechteck) return;
    const [a, b] = rechteck;
    rechteck = null;
    if (Math.abs(b[0] - a[0]) < 8 || Math.abs(b[1] - a[1]) < 8) {
      const v = [...liste].reverse().find((x) => drin(b, x));
      gewaehlt = v ? v.id : null;
    } else {
      const id = liste.reduce((m, x) => Math.max(m, x.id), 0) + 1;
      aendere([...liste, { id, typ: art, rect: norm(a, b) }], `Viertel „${ARTEN[art].text}“ gemalt`);
      gewaehlt = id;
    }
    panel(); zeichnen();
  }

  function vorschau() {
    if (!S.ebenen.viertel && !aktiv()) return;
    const c = karte.ctx;
    for (const v of liste) {
      const f = ARTEN[v.typ].farbe, [x0, z0, x1, z1] = v.rect;
      c.globalAlpha = v.id === gewaehlt ? 0.3 : 0.15;
      c.fillStyle = f; c.fillRect(x0, z0, x1 - x0, z1 - z0);
      c.globalAlpha = 1;
      karte.rechteck(v.rect, v.id === gewaehlt ? FARBE.MARKING_WHITE : f, false);
      karte.text([x0, z0 + 14 / karte.skala], ARTEN[v.typ].text, f);
    }
    if (aktiv() && rechteck) {
      karte.rechteck(norm(rechteck[0], rechteck[1]), ARTEN[art].farbe, false);
      const r = norm(rechteck[0], rechteck[1]);
      karte.text([r[2], r[3]], `${Math.round(r[2] - r[0])} × ${Math.round(r[3] - r[1])} m`, ARTEN[art].farbe);
    }
  }

  function baueUi() {
    ui = Ops.panel("viertel-panel", "Viertel", "viertel");
    ui.innerHTML = `<div class="arten">${Object.entries(ARTEN).map(([k, a]) =>
      `<button data-art="${k}"><i style="background:${a.farbe}"></i>${a.text}</button>`).join("")}</div>
      <p class="hilfe" id="vi-info"></p>
      <div class="zeile"><label><input type="checkbox" id="vi-geb" checked> Gebäude</label>
        <label><input type="checkbox" id="vi-gruen" checked> Bepflanzung</label></div>
      <div class="zeile"><button id="vi-fuellen" class="primaer">Viertel füllen</button><button id="vi-weg">Löschen</button></div>
      <p class="hilfe">Wähle eine Art, zieh ein Rechteck. Klick in ein Viertel wählt es, <kbd>Entf</kbd> löscht.
        „Füllen“ setzt passende Gebäude und Pflanzen (nur auf freie Flächen, neben den Straßen).</p>`;
    ui.querySelectorAll("[data-art]").forEach((b) => b.addEventListener("click", () => {
      art = b.dataset.art;
      const v = liste.find((x) => x.id === gewaehlt);
      if (v && v.typ !== art) aendere(liste.map((x) => (x.id === v.id ? { ...x, typ: art } : x)), "Viertelart geändert");
      panel(); zeichnen();
    }));
    ui.querySelector("#vi-fuellen").onclick = () => { const v = liste.find((x) => x.id === gewaehlt); if (v) fuellen(v); };
    ui.querySelector("#vi-weg").onclick = loeschen;
    panel();
  }

  async function init() {
    Ops.stil(`.arten { display:grid; grid-template-columns:1fr 1fr; gap:6px; margin-bottom:8px; }
      .arten button { display:flex; gap:6px; align-items:center; } .arten button i { width:10px; height:10px; border-radius:3px; }
      .arten button.aktiv { color:var(--cyan); border-color:var(--cyan); background:rgba(34,231,255,.1); }`);
    baueUi();
    Hilfe.hinweis("viertel", "Art rechts wählen · <kbd>Rechteck ziehen</kbd> malt ein Viertel · <kbd>Klick</kbd> wählt · „Viertel füllen“ setzt Gebäude und Pflanzen");
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); vorschau(); };
    karte.canvas.addEventListener("mousedown", runter, true);
    window.addEventListener("mousemove", bewegen);
    window.addEventListener("mouseup", hoch);
    window.addEventListener("keydown", (ev) => {
      if (ev.key === " ") leertaste = true;
      if (Ops.imFeld(ev) || ev.metaKey || ev.ctrlKey || ev.altKey) return;
      if (ev.key.toLowerCase() === "q") { Werkzeuge.setzeWerkzeug("viertel"); ev.preventDefault(); }
      else if (aktiv() && (ev.key === "Delete" || ev.key === "Backspace")) { loeschen(); ev.preventDefault(); }
      else if (aktiv() && ev.key === "Escape") { rechteck = null; gewaehlt = null; panel(); zeichnen(); }
    }, true);
    window.addEventListener("keyup", (ev) => { if (ev.key === " ") leertaste = false; });
    try { liste = (await (await fetch("/api/daten/viertel", { cache: "no-store" })).json()).viertel || []; } catch (_) { liste = []; }
    panel(); zeichnen();
  }
  window.addEventListener("load", init);
  return { liste: () => liste, ARTEN, flaeche };
})();
